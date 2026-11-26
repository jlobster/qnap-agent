#!/bin/sh
########################################
# qnap-agent.sh - QNAP Agent main service control script
# Usage: qnap-agent.sh {start|stop|restart|status}
#
# Architecture:
#   picoclaw-launcher  (main process)  <- managed by this script
#     └─ picoclaw gateway       <- managed by the launcher automatically, no manual intervention needed
#
# Called by the QTS init.d service framework (/etc/init.d/qnap-agent)
# Registered automatically at install time: ln -sf <this script> /etc/init.d/qnap-agent
########################################

QPKG_NAME="qnap-agent"
CONF=/etc/config/qpkg.conf
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f ${CONF} 2>/dev/null)
if [ -z "${QPKG_ROOT}" ]; then
    QPKG_ROOT="/share/CACHEDEV1_DATA/.qpkg/${QPKG_NAME}"
fi

PICOCLAW_HOME="${QPKG_ROOT}/workspace"
LAUNCHER_BIN="${QPKG_ROOT}/picoclaw-launcher"
PICOCLAW_CONFIG="${PICOCLAW_HOME}/config.json"
WATCHDOG_SCRIPT="${QPKG_ROOT}/watchdog.sh"

INIT_SCRIPT="${QPKG_ROOT}/init-system.sh"
SYSTEM_FILE="${QPKG_ROOT}/workspace/memory/SYSTEM.md"
LAST_INIT_FILE="${QPKG_ROOT}/workspace/state/last_init.txt"

PIDFILE="${QPKG_ROOT}/run/qnap-agent.pid"
WATCHDOG_PIDFILE="${QPKG_ROOT}/run/watchdog.pid"
LOGFILE="${QPKG_ROOT}/logs/qnap-agent.log"

LOG_MAX_BYTES=10485760   # 10 MB
LOG_KEEP_LINES=1000

mkdir -p "${QPKG_ROOT}/run" "${QPKG_ROOT}/logs" "${PICOCLAW_HOME}"


log() {
    if [ -f "${LOGFILE}" ]; then
        local fsize
        fsize=$(wc -c < "${LOGFILE}" 2>/dev/null || echo 0)
        if [ "${fsize}" -gt "${LOG_MAX_BYTES}" ]; then
            local tmp="${LOGFILE}.tmp"
            tail -${LOG_KEEP_LINES} "${LOGFILE}" > "${tmp}" 2>/dev/null \
                && mv "${tmp}" "${LOGFILE}"
        fi
    fi
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$1] $2" | tee -a "${LOGFILE}"
}

is_running() {
    local pid
    if [ -f "${PIDFILE}" ]; then
        pid=$(cat "${PIDFILE}" 2>/dev/null)
        if [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

validate_config() {
    case "${PICOCLAW_CONFIG}" in
        /root/.picoclaw/*)
            log "ERROR" "Abnormal config file path (${PICOCLAW_CONFIG}); the installation may be incomplete and the system default path is in use. Aborting startup"
            return 1
            ;;
    esac

    local deny_count
    deny_count=$(awk '
        /"custom_deny_patterns"/ { in_section=1 }
        in_section && /\[/        { in_array=1 }
        in_array  && /"/          { count++ }
        in_array  && /\]/         { print count+0; exit }
    ' "${PICOCLAW_CONFIG}" 2>/dev/null)

    if [ -z "${deny_count}" ]; then
        deny_count=0
    fi

    if [ "${deny_count}" -lt 3 ]; then
        log "ERROR" "Insufficient security configuration: custom_deny_patterns has only ${deny_count} rules (at least 3 required); the config file may be incorrect. Aborting startup"
        return 1
    fi

    log "INFO" "Config validation passed: path is normal, custom_deny_patterns has ${deny_count} rules"
    return 0
}

start() {
    local caller
    caller=$(get_caller_info)
    log "INFO" "Triggered by: ${caller}"
    if is_running; then
        log "INFO" "Service is already running (PID: $(cat ${PIDFILE}))"
        return 0
    fi

	if [ ! -f "${LAST_INIT_FILE}" ] || [ ! -f "${SYSTEM_FILE}" ]; then
		log "INFO" "No system collection record detected, running first-time initialization in the background..."
		if [ -f "${INIT_SCRIPT}" ]; then
			sh "${INIT_SCRIPT}" >> "${QPKG_ROOT}/logs/qnap-agent-init.log" 2>&1 &
			log "INFO" "init-system.sh is running in the background (PID: $!)"
		else
			log "WARN" "init-system.sh not found: ${INIT_SCRIPT}, skipping initialization"
		fi
	else
		log "INFO" "System information already exists (last collected: $(cat ${LAST_INIT_FILE} 2>/dev/null)), skipping initialization"
	fi

    if [ ! -f "${LAUNCHER_BIN}" ]; then
        log "ERROR" "picoclaw-launcher not found: ${LAUNCHER_BIN}"
        return 1
    fi
    if [ ! -f "${PICOCLAW_CONFIG}" ]; then
        log "ERROR" "Config file not found: ${PICOCLAW_CONFIG}"
        return 1
    fi

    if ! validate_config; then
        return 1
    fi

    log "INFO" "Starting QNAP Agent..."
    log "INFO" "Launcher: ${LAUNCHER_BIN}"
    log "INFO" "Config file: ${PICOCLAW_CONFIG}"
    log "INFO" "Working directory: ${PICOCLAW_HOME}"

    export TZ=":/etc/localtime"
    HOME="${PICOCLAW_HOME}" \
    PICOCLAW_HOME="${PICOCLAW_HOME}" \
    "${LAUNCHER_BIN}" \
        -public \
        -port 18800 \
        -console \
        -no-browser \
        "${PICOCLAW_CONFIG}" \
        >> "${LOGFILE}" 2>&1 &

    local pid=$!
    echo "${pid}" > "${PIDFILE}"
    sleep 3

    if kill -0 "${pid}" 2>/dev/null; then
        log "INFO" "Service started successfully (PID: ${pid})"
        start_watchdog
    else
        log "ERROR" "Service failed to start, check the log: ${LOGFILE}"
        rm -f "${PIDFILE}"
        return 1
    fi
}

stop() {
    local caller
    caller=$(get_caller_info)
    log "INFO" "Triggered by: ${caller}"
    if [ "${WATCHDOG_CALLING}" != "1" ]; then
        stop_watchdog
    fi

    if ! is_running; then
        log "INFO" "Service is not running"
        return 0
    fi

    local pid
    pid=$(cat "${PIDFILE}" 2>/dev/null)
    log "INFO" "Stopping service (PID: ${pid})..."
    kill "${pid}" 2>/dev/null

    local count=0
    while kill -0 "${pid}" 2>/dev/null && [ ${count} -lt 15 ]; do
        sleep 1; count=$((count + 1))
    done

    if kill -0 "${pid}" 2>/dev/null; then
        log "WARN" "Force-killing the process..."
        kill -9 "${pid}" 2>/dev/null
    fi

    rm -f "${PIDFILE}"
    log "INFO" "Service stopped"
}

restart() {
    local caller
    caller=$(get_caller_info)
    log "INFO" "Triggered by: ${caller}, spawning a separate process to perform the restart..."

    export QPKG_ROOT PIDFILE WATCHDOG_PIDFILE LOGFILE PICOCLAW_HOME \
           LAUNCHER_BIN PICOCLAW_CONFIG WATCHDOG_SCRIPT \
           INIT_SCRIPT SYSTEM_FILE LAST_INIT_FILE
    export CALLER_INFO="${caller}"

    local tmpout
    tmpout="/tmp/qnap-restart-$$.log"
    : > "${tmpout}"

    setsid sh -c '
        SOURCED=1 . "'"${QPKG_ROOT}/qnap-agent.sh"'"
        stop
        sleep 2
        start
    ' >> "${tmpout}" 2>&1 &

    local bg_pid=$!
    log "INFO" "Restart task is running in a new background process group (PID: ${bg_pid})"

    tail -f "${tmpout}" &
    local tail_pid=$!
    wait "${bg_pid}" 2>/dev/null
    sleep 1        # let tail flush the last few lines
    kill "${tail_pid}" 2>/dev/null
    wait "${tail_pid}" 2>/dev/null

    rm -f "${tmpout}"
}

get_caller_info() {
    if [ -n "${CALLER_INFO}" ]; then
        echo "${CALLER_INFO}"
        return 0
    fi

    local pid=$$
    local caller="unknown"
    local depth=0

    while [ "${pid}" -gt 1 ] && [ "${depth}" -lt 20 ]; do
        local comm ppid cmdline
        comm=$(cat /proc/${pid}/comm 2>/dev/null | tr -d '\n')
        ppid=$(awk '/^PPid:/{print $2}' /proc/${pid}/status 2>/dev/null)
        cmdline=$(cat /proc/${pid}/cmdline 2>/dev/null | tr '\0' ' ' | sed 's/ *$//')

        case "${comm}" in
            sshd)
                case "${cmdline}" in
                    *@pts/*|*@notty*)
                        local who
                        who="${cmdline#*sshd: }"
                        caller="ssh(${who})"
                        break
                        ;;
                esac
                ;;
            picoclaw*|launcher*)
                caller="agent(${comm})"
                break
                ;;
            init|s6-svscan|supervise)
                caller="init.d(${comm})"
                break
                ;;
        esac

        pid="${ppid}"
        depth=$((depth + 1))
    done

    echo "${caller}"
}

status() {
    if is_running; then
        local pid
        pid=$(cat "${PIDFILE}" 2>/dev/null)
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [INFO] Service is running (PID: ${pid})"
        echo "--- Recent log ---"
        tail -15 "${LOGFILE}" 2>/dev/null
        return 0
    else
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] [INFO] Service is not running"
        return 1
    fi
}

start_watchdog() {
    if [ -f "${WATCHDOG_PIDFILE}" ]; then
        local wpid
        wpid=$(cat "${WATCHDOG_PIDFILE}" 2>/dev/null)
        if [ -n "${wpid}" ] && kill -0 "${wpid}" 2>/dev/null; then
            log "INFO" "Watchdog is already running (PID: ${wpid}), skipping start"
            return 0
        fi
    fi

    "${WATCHDOG_SCRIPT}" >> "${QPKG_ROOT}/logs/watchdog.log" 2>&1 &
    echo $! > "${WATCHDOG_PIDFILE}"
    log "INFO" "Watchdog started (PID: $(cat ${WATCHDOG_PIDFILE}))"
}

stop_watchdog() {
    if [ ! -f "${WATCHDOG_PIDFILE}" ]; then
        return 0
    fi

    local wpid
    wpid=$(cat "${WATCHDOG_PIDFILE}" 2>/dev/null)

    if [ -n "${wpid}" ] && kill -0 "${wpid}" 2>/dev/null; then
        kill "${wpid}" 2>/dev/null
        local count=0
        while kill -0 "${wpid}" 2>/dev/null && [ ${count} -lt 10 ]; do
            sleep 1; count=$((count + 1))
        done
        kill -0 "${wpid}" 2>/dev/null && kill -9 "${wpid}" 2>/dev/null
    fi

    rm -f "${WATCHDOG_PIDFILE}"
    log "INFO" "Watchdog stopped"
}

repair_config() {
    local tpl="${QPKG_ROOT}/config/config.json.tpl"
    local cfg="${PICOCLAW_HOME}/config.json"
    local bak="${PICOCLAW_HOME}/config.json.bak"

    echo ""
    echo "  This will overwrite the existing config.json. A backup is made automatically first."
    echo "  Template source: ${tpl}"
    echo "  Target file: ${cfg}"
    echo ""
    printf "  Proceed with the repair? Type y and press Enter to continue, any other key to cancel: "
    read answer
    case "${answer}" in
        y|Y) ;;
        *)
            echo "  Cancelled, no changes made."
            return 0
            ;;
    esac
    echo ""

    log "INFO" "=== Starting config file repair ==="

    if [ ! -f "${tpl}" ]; then
        log "ERROR" "Template file does not exist: ${tpl}, cannot repair"
        return 1
    fi

    if [ -f "${cfg}" ]; then
        cp -p "${cfg}" "${bak}"
        if [ $? -eq 0 ]; then
            log "INFO" "Original config file backed up: ${bak}"
        else
            log "ERROR" "Backup failed, aborting repair"
            return 1
        fi
    else
        log "INFO" "No existing config.json found, skipping backup"
    fi

    cp "${tpl}" "${cfg}"
    sed "s#__QPKG_ROOT__#${QPKG_ROOT}#g" "${cfg}" > "${cfg}.tmp" && mv "${cfg}.tmp" "${cfg}"
    if [ $? -eq 0 ]; then
        log "INFO" "Config file regenerated from template: ${cfg}"
        log "INFO" "Install path replaced with: ${QPKG_ROOT}"
    else
        log "ERROR" "Template substitution failed, trying to restore from backup..."
        [ -f "${bak}" ] && cp -p "${bak}" "${cfg}"
        return 1
    fi

    log "INFO" "=== Config file repair complete, please restart the service: $0 restart ==="
}

[ "${SOURCED}" = "1" ] && return 0

case "$1" in
    start)         start          ;;
    stop)          stop           ;;
    restart)       restart        ;;
    status)        status         ;;
    repair-config) repair_config  ;;
    *)
        echo "Usage: $0 {start|stop|restart|status|repair-config}"
        exit 1
        ;;
esac
