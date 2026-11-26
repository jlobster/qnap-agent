#!/bin/sh
########################################
# watchdog.sh - QNAP Agent upgrade watchdog
#
# Features:
#   1. Scan the $QPKG_ROOT/update/ directory every 5 minutes
#   2. When an archive (.tar.gz / .zip / .deb) is found, extract it into the flat update/ directory
#   3. When a picoclaw binary is found, stop the main service, back up, replace, and restart
#   4. After the upgrade, clear all files in the update/ directory
#   5. Run a health check every minute and restart the main service automatically if it exits abnormally
#
# Delivering upgrade packages:
#   - Put an archive (.tar.gz / .zip / .deb) or a binary file into the update/ directory
#
# Subcommands:
#   sh watchdog.sh upgrade   Trigger one scan + upgrade immediately, without waiting for the timer
########################################

QPKG_NAME="qnap-agent"
CONF=/etc/config/qpkg.conf
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f ${CONF} 2>/dev/null)
if [ -z "${QPKG_ROOT}" ]; then
    QPKG_ROOT="/share/CACHEDEV1_DATA/.qpkg/${QPKG_NAME}"
fi

APP_ROOT="${QPKG_ROOT}/workspace"
UPDATE_DIR="${QPKG_ROOT}/update"
BACKUP_DIR="${QPKG_ROOT}/backup"
BINARY_PATH="${QPKG_ROOT}/picoclaw"
LAUNCHER_PATH="${QPKG_ROOT}/picoclaw-launcher"
PIDFILE="${QPKG_ROOT}/run/qnap-agent.pid"
SERVICE_SCRIPT="${QPKG_ROOT}/qnap-agent.sh"
LOG="${QPKG_ROOT}/logs/watchdog.log"

CHECK_INTERVAL=300   # 5 minutes: upgrade package scan interval
HEALTH_INTERVAL=60   # 1 minute: health check interval
MAX_UPGRADE_FAILS=2  # Maximum consecutive verification failures; beyond this, corrupted files are removed automatically

LOG_MAX_BYTES=10485760   # 10 MB
LOG_KEEP_LINES=1000

mkdir -p "${UPDATE_DIR}" "${BACKUP_DIR}"

GW_PORT=$(jq -r '.gateway.port // empty' "${APP_ROOT}/config.json" 2>/dev/null)
[ -z "${GW_PORT}" ] && GW_PORT=18790

log() {
    # When the log exceeds LOG_MAX_BYTES, keep the last LOG_KEEP_LINES lines
    if [ -f "${LOG}" ]; then
        fsize=$(wc -c < "${LOG}" 2>/dev/null || echo 0)
        if [ "${fsize}" -gt "${LOG_MAX_BYTES}" ]; then
            tmp="${LOG}.tmp"
            tail -${LOG_KEEP_LINES} "${LOG}" > "${tmp}" 2>/dev/null \
                && mv "${tmp}" "${LOG}"
        fi
    fi
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] [watchdog] $2" >> "${LOG}"
}

check_service_health() {
    [ -f "${PIDFILE}" ] || return 1
    pid=$(cat "${PIDFILE}" 2>/dev/null)
    [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null || return 1
    wget -q -O /dev/null --timeout=5 "http://127.0.0.1:${GW_PORT}/health" 2>/dev/null
    return $?
}

auto_restart_if_dead() {
    if ! check_service_health; then
        log "WARN" "Main service has stopped, trying to restart automatically..."
        "${SERVICE_SCRIPT}" start
        if check_service_health; then
            log "INFO" "Main service restarted successfully"
        else
            log "ERROR" "Automatic restart of the main service failed, check the log"
        fi
    fi
}

extract_archives() {
    # If a picoclaw binary already exists in update/, there is no need to process archives
    if [ -f "${UPDATE_DIR}/picoclaw" ]; then
        return 0
    fi

    found_archive=0

    for archive in "${UPDATE_DIR}"/*.tar.gz \
                   "${UPDATE_DIR}"/*.tgz    \
                   "${UPDATE_DIR}"/*.zip    \
                   "${UPDATE_DIR}"/*.deb; do
        [ -f "${archive}" ] || continue

        found_archive=1
        fname=$(basename "${archive}")
        log "INFO" "Archive found: ${fname}, starting extraction..."

        # Create a temporary extraction directory
        tmpdir=$(mktemp -d "${UPDATE_DIR}/extract_XXXXXX" 2>/dev/null)
        if [ -z "${tmpdir}" ] || [ ! -d "${tmpdir}" ]; then
            log "ERROR" "Unable to create temporary directory, skipping ${fname}"
            continue
        fi

        # Extract according to format
        extract_ok=0
        case "${archive}" in
            *.tar.gz|*.tgz)
                tar xzf "${archive}" -C "${tmpdir}" 2>/dev/null && extract_ok=1
                ;;
            *.zip)
                if command -v unzip > /dev/null 2>&1; then
                    unzip -q "${archive}" -d "${tmpdir}" 2>/dev/null && extract_ok=1
                else
                    log "WARN" "unzip is not available, cannot process ${fname}"
                fi
                ;;
            *.deb)
                # .deb internal structure: packed with ar, contains a data.tar.* payload
                if command -v ar > /dev/null 2>&1; then
                    ( cd "${tmpdir}" && ar x "${archive}" 2>/dev/null )
                    for datatgz in "${tmpdir}"/data.tar.*; do
                        [ -f "${datatgz}" ] || continue
                        tar xf "${datatgz}" -C "${tmpdir}" 2>/dev/null && extract_ok=1
                        rm -f "${datatgz}"
                    done
                    rm -f "${tmpdir}/debian-binary" "${tmpdir}/control.tar"* 2>/dev/null
                else
                    log "WARN" "ar command is not available, cannot process ${fname}"
                fi
                ;;
        esac

        if [ "${extract_ok}" -eq 1 ]; then
            filelist=$(mktemp "${UPDATE_DIR}/filelist_XXXXXX" 2>/dev/null)
            find "${tmpdir}" -type f > "${filelist}" 2>/dev/null
            while IFS= read -r fpath; do
                bname=$(basename "${fpath}")
                [ -n "${bname}" ] || continue
                mv "${fpath}" "${UPDATE_DIR}/${bname}" 2>/dev/null \
                    && log "INFO" "Extracted file: ${bname}"
            done < "${filelist}"
            rm -f "${filelist}"
            log "INFO" "${fname} extraction complete"
        else
            log "ERROR" "${fname} extraction failed, check that the format is supported"
        fi

        rm -rf "${tmpdir}"
        rm -f "${archive}"
    done

    [ "${found_archive}" -eq 0 ] && return 0
    return 0
}


clean_update_dir() {
    find "${UPDATE_DIR}" -maxdepth 1 -type f -exec rm -f {} \; 2>/dev/null || true
    find "${UPDATE_DIR}" -maxdepth 1 -type d -name 'extract_*' \
        -exec rm -rf {} \; 2>/dev/null || true
    log "INFO" "update/ directory cleared"
}

perform_upgrade() {
    new_bin="${UPDATE_DIR}/picoclaw"
    new_launcher="${UPDATE_DIR}/picoclaw-launcher"

    log "INFO" "=== Starting upgrade process ==="

    [ -s "${new_bin}" ] || { log "ERROR" "Upgrade package is empty, aborting"; return 1; }

    chmod +x "${new_bin}" 2>/dev/null
    
    # Capture the real execution output to confirm version info
    # Note: picoclaw uses the version subcommand, not the --version flag
    ver_output=$("${new_bin}" version 2>&1)
    if [ $? -ne 0 ]; then
        log "ERROR" "New picoclaw failed verification. Actual error: ${ver_output}"
        # Count cumulative verification failures
        _fc=0
        [ -f "${UPDATE_DIR}/.fail_count" ] && _fc=$(cat "${UPDATE_DIR}/.fail_count" 2>/dev/null || echo 0)
        _fc=$((_fc + 1))
        echo "${_fc}" > "${UPDATE_DIR}/.fail_count"
        if [ "${_fc}" -ge "${MAX_UPGRADE_FAILS}" ]; then
            log "ERROR" "${_fc} consecutive verification failures, treating the upgrade package as corrupted and clearing the update/ directory"
            clean_update_dir
        fi
        return 1
    fi

    # Get the new version number (use sed to extract the version after picoclaw)
    new_ver=$(HOME="${APP_ROOT}" "${new_bin}" version 2>&1 | sed -n 's/.*picoclaw //p')
    if [ -z "${new_ver}" ]; then new_ver="Unknown"; fi

    # Get the old version number (same as above)
    old_ver=$(HOME="${APP_ROOT}" "${BINARY_PATH}" version 2>&1 | sed -n 's/.*picoclaw //p')
    if [ -z "${old_ver}" ]; then old_ver="Unknown"; fi
    log "INFO" "Current version: ${old_ver} -> new version: ${new_ver}"

    log "INFO" "Stopping main service..."
    # Set WATCHDOG_CALLING=1 to tell qnap-agent.sh stop to skip stop_watchdog,
    # so the watchdog does not send SIGTERM to itself during the upgrade and interrupt it.
    WATCHDOG_CALLING=1 "${SERVICE_SCRIPT}" stop
    sleep 3
    log "INFO" "Backing up current version to ${BACKUP_DIR}/"
    mkdir -p "${BACKUP_DIR}"
    cp "${BINARY_PATH}"   "${BACKUP_DIR}/picoclaw.bak"          2>/dev/null || true
    cp "${LAUNCHER_PATH}" "${BACKUP_DIR}/picoclaw-launcher.bak" 2>/dev/null || true

    log "INFO" "Replacing the picoclaw main program..."
    mv "${new_bin}" "${BINARY_PATH}"
    chmod +x "${BINARY_PATH}"

    if [ -f "${new_launcher}" ] && [ -s "${new_launcher}" ]; then
        log "INFO" "Replacing picoclaw-launcher..."
        mv "${new_launcher}" "${LAUNCHER_PATH}"
        chmod +x "${LAUNCHER_PATH}"
    fi

    clean_update_dir
    # Verification passed, reset the failure counter
    rm -f "${UPDATE_DIR}/.fail_count"

    log "INFO" "Restarting main service..."
    "${SERVICE_SCRIPT}" start

    if check_service_health; then
        log "INFO" "=== Upgrade succeeded: ${old_ver} -> ${new_ver} ==="
    else
        log "ERROR" "Service failed to start after the upgrade, rolling back..."
        cp "${BACKUP_DIR}/picoclaw.bak"          "${BINARY_PATH}"   2>/dev/null
        [ -f "${BACKUP_DIR}/picoclaw-launcher.bak" ] && \
            cp "${BACKUP_DIR}/picoclaw-launcher.bak" "${LAUNCHER_PATH}" 2>/dev/null
        chmod +x "${BINARY_PATH}" "${LAUNCHER_PATH}" 2>/dev/null
        "${SERVICE_SCRIPT}" start
        log "WARN" "Rolled back to the backup version"
        return 1
    fi
}

scan_and_upgrade() {
    extract_archives
    if [ -f "${UPDATE_DIR}/picoclaw" ]; then
        log "INFO" "picoclaw binary found, preparing to upgrade..."
        perform_upgrade || log "ERROR" "Upgrade process failed"
    fi
}

if [ "$1" = "upgrade" ]; then
    log "INFO" "Immediate upgrade command received, skipping the timed wait and scanning now..."
    scan_and_upgrade
    exit $?
fi

log "INFO" "Watchdog started, watching directory: ${UPDATE_DIR}, check interval: ${CHECK_INTERVAL}s / health check: ${HEALTH_INTERVAL}s"

trap 'log "INFO" "Watchdog received a termination signal, exiting"; exit 0' TERM INT

LAST_CHECK=0

while true; do
    CURRENT_TIME=$(date +%s)

    # Every minute: health check
    auto_restart_if_dead

    # Every 5 minutes: scan for upgrade packages
    if [ $((CURRENT_TIME - LAST_CHECK)) -ge ${CHECK_INTERVAL} ]; then
        LAST_CHECK=${CURRENT_TIME}
        scan_and_upgrade
    fi

    sleep ${HEALTH_INTERVAL}
done
