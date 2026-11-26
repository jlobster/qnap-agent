---
name: qnap-cli-reference
description: Quick-reference cheat sheet of common QNAP QTS commands, ways to read configuration, and guidance on choosing commands.
---

# QNAP QTS CLI Command Quick Reference

> Applies to: QNAP QTS 5.x (compatible with 4.5.x)
> Use cases: when you need to pick the right QTS command, or decide whether a standard Linux command is available

---

## 1. Reading and Writing Configuration Files

```sh
# Read configuration
/sbin/getcfg <Section> <Key> -f <file path>

# Write configuration (gray-area operation, needs confirmation)
/sbin/setcfg <Section> <Key> <Value> -f <file path>

# Common read examples
/sbin/getcfg System Model -f /etc/config/uLinux.conf
/sbin/getcfg System Version -f /etc/config/uLinux.conf
/sbin/getcfg System Build -f /etc/config/uLinux.conf
/sbin/getcfg System Hostname -f /etc/config/uLinux.conf

# Read the install path of any app
/sbin/getcfg <AppName> Install_Path -f /etc/config/qpkg.conf

# Resolve the install directory dynamically (recommended form for scripts, more robust)
QPKG_NAME="container-station"
QPKG_DIR=$(/bin/sed -nr ":s /^\[$QPKG_NAME\]/ b o; n; b s; :o n; /^\[/ q; /^Install_Path[ ]*=/ {s/.*=[ ]*// p; q;} b o;" "/etc/config/qpkg.conf")
```

---

## 2. QPKG Package Management

```sh
# List all installed QPKGs
/sbin/getcfg -f /etc/config/qpkg.conf -a | grep '^\[' | tr -d '[]'

# Query the status of a single package
# Query app status: /sbin/getcfg <AppName> Enable -f /etc/config/qpkg.conf

# List all packages and their status
# List all QPKGs: /sbin/getcfg -f /etc/config/qpkg.conf -a | grep '^[' | tr -d '[]'

# Install a QPKG (from a local file)
/usr/sbin/qpkg_cli --install <qpkg file path>

# Browse a third-party app's directory (read-only)
QPKG_NAME="<AppName>"
QPKG_DIR=$(/bin/sed -nr ":s /^\[$QPKG_NAME\]/ b o; n; b s; :o n; /^\[/ q; /^Install_Path[ ]*=/ {s/.*=[ ]*// p; q;} b o;" "/etc/config/qpkg.conf")
ls "${QPKG_DIR}"
ls "${QPKG_DIR}"/*.sh 2>/dev/null
```

Constraints:
- Except for the `qnap-agent` directory itself, treat `.qpkg/<app>` directories as read-only
- Do not write to, overwrite, or replace third-party app files

---

## 3. Storage and Disk Commands

```sh
# Disk usage
df -h
df -h /share/

# Block device list
lsblk
cat /proc/partitions

# Mount information
mount | grep share

# LVM (storage pools / volumes)
/usr/sbin/lvm lvs 2>/dev/null    # Logical volumes
/usr/sbin/lvm vgs 2>/dev/null    # Volume groups
/usr/sbin/lvm pvs 2>/dev/null    # Physical volumes

# RAID status
cat /proc/mdstat
mdadm --detail /dev/md0 2>/dev/null

# Disk information
hdparm -I /dev/sda | grep -E 'Model|Serial|Firmware|capacity'
smartctl -H /dev/sda 2>/dev/null
```

---

## 4. Network Commands

```sh
# Network interfaces
ip addr show
ip route show

# Listening ports
netstat -tlnp 2>/dev/null || ss -tlnp
netstat -ulnp 2>/dev/null || ss -ulnp

# Connectivity
ping -c 4 8.8.8.8
nslookup google.com
curl -I --connect-timeout 5 https://www.google.com

# DNS
cat /etc/resolv.conf
cat /etc/hosts

# Firewall (read-only)
iptables -L -n -v 2>/dev/null
```

---

## 5. Process and Resource Commands

```sh
# Process list
ps aux
ps aux | grep <process name> | grep -v grep

# Memory
free -m
cat /proc/meminfo | grep -E 'MemTotal|MemFree|Cached|Buffers'

# CPU
uptime
cat /proc/cpuinfo | grep -E 'model name|cpu MHz|processor' | sort -u

# Disk I/O
iostat -x 1 3 2>/dev/null

# Combined system load and resources
vmstat 1 5

# Docker resources
docker stats --no-stream
```

---

## 6. Log Commands

```sh
# Main system log
tail -100 /var/log/messages
grep -iE 'error|fail|warn|critical' /var/log/messages | tail -50

# Kernel log
dmesg | tail -30
dmesg | grep -iE 'error|fail|I/O error'

# qnap-agent logs
tail -50 ${QPKG_ROOT}/log/watchdog.log
tail -50 ${QPKG_ROOT}/log/qnap-agent.log
cat /var/log/qnap-agent-init.log

# Docker logs
docker logs <container name>
docker logs --tail 100 <container name>
```

---

## 7. Service Management Commands

```sh
# Standard QTS service management
/etc/init.d/<service name> start
/etc/init.d/<service name> stop
/etc/init.d/<service name> restart
/etc/init.d/<service name> status

# List all service scripts
ls /etc/init.d/

# Common services
/etc/init.d/smbd         # Samba
/etc/init.d/nfsd         # NFS
/etc/init.d/ftpd         # FTP
/etc/init.d/sshd         # SSH
/etc/init.d/dlna         # DLNA

# qnap-agent's own service (you may run these yourself)
${QPKG_ROOT}/qnap-agent.sh status
${QPKG_ROOT}/qnap-agent.sh restart
```

---

## 8. File Operation Commands

```sh
# Find
find /share/<path>/ -name "*.mp4" 2>/dev/null
find /share/<path>/ -type f -size +1G 2>/dev/null
find /share/<path>/ -type f -mtime -7 2>/dev/null

# Copy (with progress)
rsync -avh --progress /share/source/ /share/target/

# Compress / extract
tar czf archive.tar.gz /share/target/
tar xzf archive.tar.gz -C /share/dest/
zip -r archive.zip /share/target/
unzip archive.zip -d /share/dest/

# View permissions
ls -la /share/<path>/
stat /share/<path>/filename
getfacl /share/<path>/filename 2>/dev/null
```

---

## 9. qnap-agent Path Quick Reference

```text
${QPKG_ROOT}/qnap-agent.sh             Service script
${QPKG_ROOT}/init-system.sh            Initialization script
${QPKG_ROOT}/watchdog.sh               Watchdog script
| `${QPKG_ROOT}/workspace/`                 PicoClaw working directory
| `${QPKG_ROOT}/picoclaw`                   Main program
| `${QPKG_ROOT}/picoclaw-launcher`          Launcher
| `${QPKG_ROOT}/workspace/config.json`      Runtime configuration
| `${QPKG_ROOT}/workspace/.security.yml`    Credentials file
| `${QPKG_ROOT}/workspace/skills/`          Skills directory
| `${QPKG_ROOT}/workspace/sessions/`        Sessions directory
| `${QPKG_ROOT}/workspace/memory/`          Memory directory
| `${QPKG_ROOT}/workspace/state/`           State directory
| `${QPKG_ROOT}/workspace/cron/`            Scheduled tasks directory
${QPKG_ROOT}/update/                   Upgrade package directory
${QPKG_ROOT}/backup/                   Backup directory
${QPKG_ROOT}/run/                      PID file directory
${QPKG_ROOT}/log/                      Log directory
${QPKG_ROOT}/scripts/                  Helper scripts directory
${QPKG_ROOT}/tools/                    Extra tools directory
```

---

## 10. Linux vs QTS Command Comparison

| Standard Linux | QTS status | Correct approach |
|---|---|---|
| `systemctl status <svc>` | Incomplete | `/etc/init.d/<svc> status` |
| `journalctl -xe` | Does not exist | `tail /var/log/messages` |
| `apt install <pkg>` | Forbidden | Download a static binary into tools/ |
| `source file.sh` | Not supported by ash | `. file.sh` |
| `[[ condition ]]` | bash extension | `[ condition ]` |
| `lsb_release -a` | Does not exist | `cat /etc/os-release` |
| `timedatectl` | Does not exist | `date` + `getcfg` |
| `nohup cmd &` | Does not exist | `bash -c 'cmd' & disown` |

---

## 11. Principles for Choosing Commands

1. Prefer native QTS commands (getcfg, /etc/init.d/)
2. When unsure, look first with `ls /etc/init.d/` and `cat /etc/config/`
3. Do not carry Debian/Ubuntu/CentOS habits straight over to QTS
4. Prefer POSIX sh syntax for scripts (compatible with BusyBox ash)
5. When a tool does not exist, put it in ${QPKG_ROOT}/tools/; do not install system packages

---

## 12. Rules for Safely Downloading Tools

> Applies to: downloading tool binaries into the tools/ directory with curl/wget
> Trigger: the user asks to download a tool, upgrade a tool version, or replace a binary in tools/

### 12.1 Confirm the correct download link

Download URL format for a GitHub Release:

- **Correct**: `https://github.com/<owner>/<repo>/releases/download/<tag>/<binary-file>`
- **Wrong**: `https://github.com/<owner>/<repo>` (this is the home page HTML)
- **Wrong**: `https://github.com/<owner>/<repo>/releases/tag/<tag>` (this is the Release page HTML)

**Golden rule: the last segment of the URL path should be a file name, not a page path.**

### 12.2 Pre-check required before downloading

First use a HEAD request to check whether the link returns a binary:

```sh
curl -sI "https://github.com/<owner>/<repo>/releases/download/<tag>/<binary>" | grep -i content-type
```

- Expected output: `content-type: application/octet-stream` or `application/gzip`
- Dangerous output: `content-type: text/html` (you are downloading a web page, not a file!)

### 12.3 Download to a temporary file first, move it after confirming

```sh
# 1. Download to a temporary file
curl -L -o /tmp/new-tool "https://..."

# 2. Verify the file type
file /tmp/new-tool
# Expected: ELF 64-bit LSB executable, ... or GZip compressed data

# 3. Check the file size and confirm it is reasonable
ls -lh /tmp/new-tool
# Only a size of several hundred KB or more is likely a real binary

# 4. Once confirmed, back up the old file (safety first!)
cp tools/sqlite3 tools/sqlite3.bak.$(date +%Y%m%d%H%M%S)

# 5. Move the new file into place
cp /tmp/new-tool tools/sqlite3
chmod +x tools/sqlite3

# 6. Basic functionality test
tools/sqlite3 --version 2>&1 || tools/sqlite3 -version 2>&1
```

### 12.4 Common download traps

| Scenario | Trap | Correct approach |
|------|------|----------|
| GitHub Release download | Visiting the repo home page or the Release page returns HTML | Must use the Release asset direct link (`/releases/download/<tag>/<file>`) |
| GitHub mirror sites | A mirror may return a different content type | Pre-check with `curl -sI` as well |
| SourceForge | The download page is usually HTML | Use a direct link, or use `wget` with a cookie |
| Official site behind a CDN | May return a 302 redirect to the CDN | Follow redirects with `-L` |
| raw.githubusercontent.com | When fetching source you may get HTML instead of code | Confirm the path is `/raw/` and not `/blob/` |

### 12.5 Incident recovery procedure

If you accidentally downloaded an invalid file and overwrote the original tool:

1. **Stop using that tool immediately** to avoid causing more errors
2. **Check whether a backup exists**: `ls -la tools/<tool>*bak*`
3. **If there is a backup**: `cp tools/<tool>.bak.<date> tools/<tool>`
4. **If there is no backup**: get the correct version again from another source (a same-named tool in an installed QPKG, a manual download from the official release page, and so on)
5. **Verify after recovery**: `file tools/<tool> && tools/<tool> --version`

### 12.6 Preventive measures

- **If it works, leave it alone** — do not proactively upgrade a tool that works well
- **When you must upgrade, keep the old backup** — back up the original file before replacing it
- **Verify first, then overwrite** — always follow the steps in 12.3: temporary file → verify → back up → move
- **Stay wary of GitHub Release links** — confirm the URL structure is correct before using it
