---
name: qnap-agent-upgrade
description: qnap-agent binary, skill, and script update procedures, workspace backup, and upgrade rollback rules.
---

# Agent Self-Upgrade Procedure

> Scope: qnap-agent binary upgrades, skill updates, script updates, and rollback
> When to use: the user asks to upgrade the agent, or to check whether the project has new content

---

## 1. Upgrade Types

| Type | Content | How to run |
|---|---|---|
| Plugin package upgrade | The whole qnap-agent (binaries, skills, scripts) | Download the `.qpkg` installer and install it manually through App Center |
| Content hot update | Individual skill files (`.md`) or tool scripts (`.sh`) | Pull the latest files, compare, and merge incrementally |
| Binary upgrade | `picoclaw` / `picoclaw-launcher` | Download to `${QPKG_ROOT}/update/`; `watchdog.sh` handles it |

---

## 2. Update Sources and Procedure

### 2.1 qnap-agent plugin update

**Project URL:** https://github.com/iranee/qnap-agent/releases

**Case A: a new installer (.qpkg) is available**

1. **Back up first**: suggest that the user back up `workspace/memory/` and `workspace/config.json` to a location outside the install directory (such as a shared folder), so that a failed upgrade cannot cost them their memory
2. Tell the user to download the latest `.qpkg` file from the URL above
3. The user completes the upgrade through QTS App Center → Install Manually → upload the `.qpkg`
4. The installer automatically backs up user data, updates all files, and restores user data

**Case B: no new installer, only individual skill file or script updates**

1. Pull the latest `.md` or `.sh` files from the project repository
2. Do a **line-by-line comparison** (`diff`) against the files currently in use
3. **Merge the updated/corrected content incrementally** into the existing files:
   - **Do not overwrite wholesale**, to avoid losing content the agent accumulated on its own during use (such as `qnap-learned-*` skills and a MEMORY.md the user has modified)
   - Change only the parts that differ, and keep locally added content
4. When scripts are updated, remind the user to restart the service: `${QPKG_ROOT}/qnap-agent.sh restart`

### 2.2 picoclaw binary update

**Project URL:** https://github.com/sipeed/picoclaw/releases

1. Download the binary matching the NAS architecture (`uname -m`)
2. Put it in the `${QPKG_ROOT}/update/` directory
3. `watchdog.sh` scans every 5 minutes; when it finds the file it runs: stop service → back up → replace → restart
4. You can also trigger it manually: `sh ${QPKG_ROOT}/watchdog.sh upgrade`

---

## 3. picoclaw Binary Upgrade (Manual)

```sh
QPKG_NAME="qnap-agent"
CONF=/etc/config/qpkg.conf
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f ${CONF} 2>/dev/null)
UPDATE_DIR="${QPKG_ROOT}/update"
ARCH=$(uname -m)

LATEST=$(curl -s https://api.github.com/repos/sipeed/picoclaw/releases/latest \
  | grep '"tag_name"' | cut -d'"' -f4)

CURRENT=$( "${QPKG_ROOT}/picoclaw" version 2>/dev/null | head -1)

DOWNLOAD_URL="https://github.com/sipeed/picoclaw/releases/download/${LATEST}/picoclaw-linux-${ARCH}"
curl -L "${DOWNLOAD_URL}" -o "${UPDATE_DIR}/picoclaw"
chmod +x "${UPDATE_DIR}/picoclaw"

if "${UPDATE_DIR}/picoclaw" version > /dev/null 2>&1; then
    echo "Upgrade package is ready; the watchdog will complete the upgrade automatically."
fi
```

Principles:

- Do not replace a running binary directly.
- Once the binary is in `update/`, let `watchdog.sh` handle the rest.

---

## 4. Skill Updates

The skills directory is currently:

```text
${QPKG_ROOT}/workspace/skills/
```

Update principles:

- Add new files directly.
- For files that already exist, compare first, then confirm before overwriting.
- When the changes are large, show the differences first, then update.
- For learned skills `qnap-learned-*`, keep the user's local content.

---

## 5. Script Updates

The scripts in the root directory are currently:

- `${QPKG_ROOT}/qnap-agent.sh`
- `${QPKG_ROOT}/init-system.sh`
- `${QPKG_ROOT}/watchdog.sh`

When updating scripts:

- Back up the old file first
- Then replace it with the new file
- Keep the execute permission
- When the change affects service behavior, remind the user to restart the service

---

## 6. Manual Upgrade When the Watchdog Fails

```sh
QPKG_NAME="qnap-agent"
CONF=/etc/config/qpkg.conf
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f ${CONF} 2>/dev/null)

${QPKG_ROOT}/qnap-agent.sh stop
mv ${QPKG_ROOT}/update/picoclaw ${QPKG_ROOT}/picoclaw
chmod +x ${QPKG_ROOT}/picoclaw
${QPKG_ROOT}/qnap-agent.sh start
```

If a launcher is included as well:

```sh
mv ${QPKG_ROOT}/update/picoclaw-launcher ${QPKG_ROOT}/picoclaw-launcher
chmod +x ${QPKG_ROOT}/picoclaw-launcher
```

---

## 7. Rollback

```sh
BACKUP_DIR="${QPKG_ROOT}/backup"

cp "${BACKUP_DIR}/picoclaw.bak" "${QPKG_ROOT}/picoclaw"
chmod +x "${QPKG_ROOT}/picoclaw"

if [ -f "${BACKUP_DIR}/picoclaw-launcher.bak" ]; then
    cp "${BACKUP_DIR}/picoclaw-launcher.bak" "${QPKG_ROOT}/picoclaw-launcher"
    chmod +x "${QPKG_ROOT}/picoclaw-launcher"
fi

${QPKG_ROOT}/qnap-agent.sh start
```

---

## 8. Version and Log Checks

```sh
${QPKG_ROOT}/picoclaw version
tail -50 ${QPKG_ROOT}/log/watchdog.log
tail -50 ${QPKG_ROOT}/log/qnap-agent.log
cat ${QPKG_ROOT}/log/qnap-agent-init.log
```

---

## 9. Regular Workspace Backup

### 9.1 Why back up

The workspace directory holds all of the agent's runtime data: config.json (the core gateway configuration), memory/ (conversation memory), skills/ (skill knowledge), and state/ (system state). Plugin upgrades, disk failures, and mistaken operations can all cause data loss. **Suggest that the user set up a dedicated backup directory in a QNAP shared folder and regularly save a full snapshot of the workspace there.**

### 9.2 Set up the backup directory

Suggest that the user create a dedicated directory in a QNAP shared folder, for example:

```text
/share/<shared-folder-name>/qnap-agent-backup/
```

> Choose a location the user can read and write (such as Public or home), and make sure it will not be overwritten when the plugin is upgraded or reinstalled.

### 9.3 What to back up

| Backup target | Path | Importance |
|---------|------|---------|
| Gateway configuration | `workspace/config.json` | Required |
| Conversation memory | `workspace/memory/` | Required |
| Skill knowledge | `workspace/skills/` | Recommended |
| System state | `workspace/state/` | Optional |

### 9.4 Backup script

With the user's confirmation, the agent may save the following script to `scripts/workspace-backup.sh`:

```sh
#!/bin/sh
# Regular workspace backup script
# Usage: sh scripts/workspace-backup.sh [backup target directory]

QPKG_NAME="qnap-agent"
CONF=/etc/config/qpkg.conf
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f ${CONF} 2>/dev/null)
WORKSPACE="${QPKG_ROOT}/workspace"

# Backup target directory (argument 1, or the default path)
BACKUP_DIR="${1:-/share/Public/qnap-agent-backup}"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/workspace-backup-${TIMESTAMP}.tar.gz"

# Check the source directory
if [ ! -d "${WORKSPACE}" ]; then
    echo "Error: workspace directory does not exist: ${WORKSPACE}"
    exit 1
fi

# Create the backup directory
mkdir -p "${BACKUP_DIR}"

# Pack the backup (excluding unneeded temporary files)
tar czf "${BACKUP_FILE}" \
    --exclude='*.tmp' \
    --exclude='__pycache__' \
    -C "$(dirname ${WORKSPACE})" \
    "$(basename ${WORKSPACE})"

if [ $? -eq 0 ]; then
    SIZE=$(du -sh "${BACKUP_FILE}" | cut -f1)
    echo "Backup complete: ${BACKUP_FILE} (${SIZE})"
else
    echo "Backup failed"
    exit 1
fi

# Automatic cleanup: keep only the 5 most recent backups
cd "${BACKUP_DIR}" && ls -1t workspace-backup-*.tar.gz | tail -n +6 | xargs rm -f 2>/dev/null
echo "Current number of backups: $(ls -1 workspace-backup-*.tar.gz 2>/dev/null | wc -l)"
```

### 9.5 Run it regularly

The user can set up a regular backup with the QTS Task Scheduler or picoclaw cron, for example every day at 3 a.m.:

```sh
# QTS crontab method
echo "0 3 * * * /bin/sh ${QPKG_ROOT}/workspace/scripts/workspace-backup.sh /share/Public/qnap-agent-backup >> ${QPKG_ROOT}/log/backup.log 2>&1" >> /etc/config/crontab
/etc/init.d/crond.sh restart
```

### 9.6 Restore a backup

```sh
# 1. Stop the service first
${QPKG_ROOT}/qnap-agent.sh stop

# 2. Back up the current workspace (in case the restore fails)
cp -r ${QPKG_ROOT}/workspace ${QPKG_ROOT}/workspace.pre-restore

# 3. Extract to restore (overwrites)
tar xzf /share/Public/qnap-agent-backup/workspace-backup-XXXXXXXX_XXXXXX.tar.gz \
    -C ${QPKG_ROOT}/

# 4. Restart the service
${QPKG_ROOT}/qnap-agent.sh start
```

### 9.7 Pre-upgrade backup reminder

Before running any upgrade operation (plugin package upgrade, binary upgrade, skill update), **you must first remind the user to run a manual backup**:

> Suggest running `sh scripts/workspace-backup.sh` first to back up the current workspace, and only then performing the upgrade.

---

## 10. Safety Requirements

- Before upgrading, confirm the current version and the target version.
- Back up before updating skills or scripts.
- For binary replacement, prefer going through the watchdog.
- Before rolling back, confirm the contents of the most recent backup directory.

Current actual paths:

- Service script: `${QPKG_ROOT}/qnap-agent.sh`
- Initialization script: `${QPKG_ROOT}/init-system.sh`
- Watchdog script: `${QPKG_ROOT}/watchdog.sh`
- Main program: `${QPKG_ROOT}/picoclaw`
- Launcher: `${QPKG_ROOT}/picoclaw-launcher`
- Upgrade directory: `${QPKG_ROOT}/update`
- Backup directory: `${QPKG_ROOT}/backup`
- Workspace backup: `/share/Public/qnap-agent-backup` (user-defined)
---
name: qnap-agent-upgrade
description: qnap-agent binary, skill, and script update procedures, workspace backup, and upgrade rollback rules.
---




## 11. Fallback Strategy When a Tool Call Fails (Three-Question Principle)

> When a tool call fails, do not blindly retry the same kind of approach. Run a systematic "three questions" assessment before deciding the next step.

### Trigger conditions

Enter the three-question process immediately when any of the following happens:

- A tool call is blocked by a security rule
- A tool call returns an error (command not found, insufficient permissions, execution failure)
- Two consecutive failures in the same direction
- The user points out "you keep trying the same direction"

### The three-question process

**Question 1: What is plan B?**
Before executing, you must be clear about the alternative and its execution path. If there is no plan B, tell the user directly and stop trying.

**Question 2: What was the cause of failure, and what is the essential difference?**
After each failure you must state: what was the cause of the last failure? What is essentially different this time? If it is essentially the same (for example, just switching to a different package manager), do not continue.

**Question 3: Keep trying vs. tell the user?**
After 2 failures in the same direction you must evaluate: if there is a clear new path, continue; otherwise tell the user about the limitation and offer alternatives, so that the user can decide for themselves.

### Decision rules

| Rule | Description |
|------|------|
| No plan B, no attempt | With no alternative, tell the user |
| Essentially the same, no retry | Renaming something does not make it a new approach |
| Two failures, must evaluate | After 2 failures in the same direction you must evaluate the value |
| After a failure, must reply | Every failure must be explained in the reply |

---

## 12. Context Recovery After a Restart

> A restart is not a break, it is a continuation. After the agent runs restart, it must restore continuity of context.

### Temporary memory file path

Use the workspace-relative path, which the agent can read and write directly:

```
workspace/tmp/restart_context.json
```

The corresponding full path (for shell scripts):

```sh
QPKG_ROOT=$(/sbin/getcfg qnap-agent Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
CONTEXT_FILE="${QPKG_ROOT}/workspace/tmp/restart_context.json"
mkdir -p "${QPKG_ROOT}/workspace/tmp"
```

### Before the restart: save a context snapshot

Every time before you are about to run restart, write this first:

```json
{
  "timestamp": "2026-06-10 14:00:00",
  "trigger": "Description of the trigger reason",
  "last_command": "qnap-agent.sh restart",
  "pending_tasks": [
    "Task 1 to continue after the restart",
    "Task 2 to continue after the restart"
  ],
  "conversation_context": "Brief context of the current conversation"
}
```

Required fields: `timestamp`, `trigger`, `last_command`, `pending_tasks`, `conversation_context`

### After the restart: recover immediately

As soon as the service is back:

```sh
CONTEXT_FILE="${QPKG_ROOT}/workspace/tmp/restart_context.json"
if [ -f "${CONTEXT_FILE}" ]; then
    cat "${CONTEXT_FILE}"
    rm "${CONTEXT_FILE}"
fi
```

Recovery steps: read the file → report to the user "The service has restarted. I was in the middle of [xxx], and I'm continuing now..." → run pending_tasks → clean up the file

### Notes

- `workspace/tmp/` is cleared when the system restarts (unlike `/tmp`, this is a disk path, but it is semantically used for temporary data)
- Do not include destructive operations (delete, format, etc.) in pending_tasks
- The context file is pure JSON, which makes it easy to parse programmatically
