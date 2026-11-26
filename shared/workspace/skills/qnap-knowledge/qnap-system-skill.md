---
name: qnap-system
description: QNAP QTS system structure, paths, service management, command differences, the QPKG mechanism, and system-level operating rules.
---

# QTS Core System Knowledge

> Applies to: QNAP QTS 5.x (compatible with 4.5.x)
> Use cases: system queries, path decisions, service management, reading configuration, QPKG app management

---

## 1. [Required Reading] QTS Filesystem Persistence Rules

> ⚠️ This is the easiest trap to fall into on QTS. If you do not understand it, many changes will "stop working" after a reboot and you will not know why.
> For detailed pitfalls see: `qnap-skills/qnap-quirks-skill.md`

### QTS storage layers (which directories vanish after a reboot)

```sh
# Quickly check the persistence of the current directory
df -h | head -20
# Look at the mount type of "/": none/ramdisk/tmpfs → RAM disk, cleared on reboot

# ❌ Cleared on reboot:
/                  # RAM disk root (16-400MB)
/tmp/              # tmpfs
/root/             # On the RAM disk
/var/run/          # On the RAM disk (except PID files, which is normal behavior)
/opt/              # Symlink aggregation point, recreated by QPKGs after reboot

# ✅ Kept after reboot (persistent):
/etc/config/       # QNAP core configuration directory (mounted from HDA_ROOT)
/share/            # All user data (on HDD/SSD)
${QPKG_ROOT}/      # QPKG install directory (on /share/)
```

**Practical rules**:
- Put configuration in `/etc/config/`, data in `/share/`, and tools in `${QPKG_ROOT}/tools/`
- Put all temporary things (PIDs, temporary log files) in `/tmp/` or `/var/run/` (valid until reboot)
- `/root/` is not persistent; SSH public keys are actually stored in `/etc/config/ssh/authorized_keys`

## 2. QTS ≠ Standard Linux

### 1.1 Missing or incomplete tools

| Standard Linux tool | QTS status | Correct approach |
|---|---|---|
| `lsb_release` | Does not exist | `cat /etc/os-release` or `getcfg System Version` |
| `apt/dpkg/yum/dnf` | Does not exist | Do not install system packages |
| `systemctl` | Incomplete | `/etc/init.d/<service> start/stop/restart/status` |
| `journalctl` | Does not exist | `cat /var/log/messages` + `dmesg` |
| `nohup` | Does not exist | `bash -c '...' & disown` |
| `timedatectl` | Does not exist | `date` + `getcfg` |
| `hostnamectl` | Does not exist | `hostname` + `getcfg System Hostname` |
| `useradd/usermod` | Exist but must not be used | Manage through the QTS web interface |
| `screen/tmux` | Do not exist | `bash -c '...' & disown` or `at` |
| `htop/glances` | Do not exist | `top`, or put them in `${QPKG_ROOT}/tools/` |
| `jq` | Does not exist | Put it in `${QPKG_ROOT}/tools/jq` |
| `smartctl` | Non-standard path | `/usr/local/sbin/smartctl` or `tools/smartctl` |

### 1.2 Shell environment

```sh
/bin/sh   →  BusyBox ash (not bash; some syntax is unsupported)
/bin/bash →  Usually present, but an old version (4.x)
```

**Key ash vs bash differences (avoid the pitfalls):**

```sh
# ❌ bash extensions, unsupported in ash
[[ -f file ]]          → use  [ -f file ]  instead
source ./config.sh     → use  . ./config.sh  instead
arr=(a b c)            → ash has no arrays
echo "${var,,}"        → ash has no case conversion
$'\n'                  → unsupported in some ash versions

# ✅ POSIX-compatible forms
[ -f file ]
. ./config.sh
# Use a temporary file or string concatenation instead of arrays

# ❌ bash here-doc is unstable in some ash versions
cat << 'EOF'
content
EOF
# ✅ Safer form
printf '%s\n' 'content'
```

---

## 2. QNAP-Specific Command System

### 2.1 getcfg / setcfg (the most important)

```sh
# Read configuration (format: getcfg <Section> <Key> [-d <default>] -f <file>)
/sbin/getcfg <AppName> Install_Path -f /etc/config/qpkg.conf
/sbin/getcfg System Model -f /etc/config/uLinux.conf
/sbin/getcfg System Version -f /etc/config/uLinux.conf
/sbin/getcfg System Build -f /etc/config/uLinux.conf
/sbin/getcfg System Hostname -f /etc/config/uLinux.conf
/sbin/getcfg eth0 IPAddress -f /etc/config/network.conf
/sbin/getcfg eth0 DHCP -f /etc/config/network.conf

# Look up default shared folder names
/sbin/getcfg SHARE_DEF defVolMP    -f /etc/config/def_share.info   # Main volume mount point
/sbin/getcfg SHARE_DEF defWeb      -d Qweb -f /etc/config/def_share.info
/sbin/getcfg SHARE_DEF defDownload -d Qdownload -f /etc/config/def_share.info
/sbin/getcfg SHARE_DEF defMultimedia -d Qmultimedia -f /etc/config/def_share.info

# Check whether a QPKG is enabled
/sbin/getcfg <AppName> Enable -u -d FALSE -f /etc/config/qpkg.conf
# Returns TRUE → enabled, FALSE → disabled

# List all QPKG names
/sbin/getcfg -f /etc/config/qpkg.conf -a | grep '^\[' | tr -d '[]'
```

### 2.2 Resolving a QPKG path (two ways; the sed way is more robust)

```sh
# Way 1: getcfg (simple)
QPKG_ROOT=$(/sbin/getcfg <AppName> Install_Path -f /etc/config/qpkg.conf)

# Way 2: sed (more robust, does not depend on the getcfg executable path)
QPKG_NAME="<AppName>"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)

# Verify the path
echo "Path: ${QPKG_ROOT}"
ls "${QPKG_ROOT}"

# Read the app's startup script (to understand the app's structure)
ls "${QPKG_ROOT}"/*.sh 2>/dev/null
cat "${QPKG_ROOT}"/<AppName>.sh 2>/dev/null | head -80
```

### 2.3 Service management

```sh
# QNAP service management (standard way)
/etc/init.d/<service> start
/etc/init.d/<service> stop
/etc/init.d/<service> restart
/etc/init.d/<service> status

# List all services
ls /etc/init.d/

# Common services
/etc/init.d/smbd        # Samba
/etc/init.d/nfsd        # NFS
/etc/init.d/ftpd        # FTP
/etc/init.d/sshd        # SSH
/etc/init.d/Qthttpd     # QTS web server (starting/stopping it affects the QTS interface!)
/etc/init.d/dlna        # DLNA
```

### 2.4 System notifications (QNAP-specific)

```sh
# Send a system notification (used for QPKG service install/start messages)
/usr/local/sbin/notify send -A A039 -C C001 -M 46 -l info -t 3 \
  "[{0}] {1} {2} installed successfully" "qnap-agent" "Agent" "1.0"
```

---

## 3. Current qnap-agent Path Baseline

```sh
QPKG_NAME="qnap-agent"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
```

| Path | Description |
|---|---|
| `${QPKG_ROOT}/qnap-agent.sh` | Main service script (start/stop/restart) |
| `${QPKG_ROOT}/init-system.sh` | Initialization script |
| `${QPKG_ROOT}/watchdog.sh` | Watchdog process |
| `${QPKG_ROOT}/update/` | Upgrade package directory |
| `${QPKG_ROOT}/backup/` | Backup directory |
| `${QPKG_ROOT}/run/` | PID file directory (such as `agent.pid`) |
| `${QPKG_ROOT}/log/` | Log directory |
| `${QPKG_ROOT}/scripts/` | Helper scripts |
| `${QPKG_ROOT}/tools/` | Extra tools (jq, ffprobe, static binaries) |
| `${QPKG_ROOT}/workspace/` | PicoClaw working directory |
| `${QPKG_ROOT}/picoclaw` | Main program |
| `${QPKG_ROOT}/picoclaw-launcher` | Launcher |
| `${QPKG_ROOT}/workspace/config.json` | Runtime configuration |
| `${QPKG_ROOT}/workspace/.security.yml` | Credentials file |
| `${QPKG_ROOT}/workspace/skills/` | Skills directory |
| `${QPKG_ROOT}/workspace/sessions/` | Sessions directory |
| `${QPKG_ROOT}/workspace/memory/` | Memory directory |
| `${QPKG_ROOT}/workspace/state/` | State directory |
| `${QPKG_ROOT}/workspace/cron/` | Scheduled tasks directory |

**Managing the qnap-agent service itself (you may run these yourself, no confirmation needed):**
```sh
${QPKG_ROOT}/qnap-agent.sh status
${QPKG_ROOT}/qnap-agent.sh restart
```

---

## 4. Key System Paths

```text
/share/                           Entry point for shared folder mounts
/share/CACHEDEV1_DATA/            Data root of storage pool 1
/share/CACHEDEV2_DATA/            Data root of storage pool 2
/share/CACHEDEV1_DATA/.qpkg/     Install directory of all QPKG apps
/etc/config/                      QNAP configuration directory (writes need confirmation)
/etc/config/qpkg.conf             QPKG install records
/etc/config/uLinux.conf           System information
/etc/config/network.conf          Network configuration
/etc/config/smb.conf              Samba configuration
/etc/config/def_share.info        Default shared folder path mapping
/var/log/messages                 Main system log
/var/run/                         PID file directory
/tmp/                             Temporary directory (cleared on reboot)
```

---

## 5. Common System Query Commands

```sh
# System version
cat /etc/os-release
uname -a
/sbin/getcfg System Model -f /etc/config/uLinux.conf
/sbin/getcfg System Version -f /etc/config/uLinux.conf

# Hardware
cat /proc/cpuinfo | grep -E 'model name|processor' | sort -u
free -m
cat /proc/meminfo | grep -E 'MemTotal|MemFree|Cached'

# Storage
df -h
lsblk
cat /proc/mdstat
mount | grep share

# Network
ip addr show
ip route show

# Processes
ps aux | head -30
uptime
vmstat 1 3

# Logs
tail -100 /var/log/messages
dmesg | tail -30
```

---

## 6. Running Background Tasks

QTS has no `nohup`. The correct way to run a background task:

```sh
# Way 1 (recommended)
bash -c 'long_command > /tmp/output.log 2>&1' & disown

# Way 2: with PID recording
bash -c 'long_command > /tmp/output.log 2>&1 & echo $! > /var/run/task.pid'

# View background jobs
jobs
ps aux | grep long_command
```

---

## 7. Installing Extra Tools (Static Binaries Only)

```sh
TOOLS_DIR="${QPKG_ROOT}/tools"
mkdir -p "${TOOLS_DIR}"

# Example: jq (JSON processing tool)
# Check the architecture
uname -m   # x86_64 / aarch64 / armv7l

# x86_64 static jq (the jq command is actually already built in)
curl -L "https://github.com/jqlang/jq/releases/latest/download/jq-linux-amd64" \
  -o "${TOOLS_DIR}/jq"
chmod +x "${TOOLS_DIR}/jq"

# Usage
"${TOOLS_DIR}/jq" '.key' data.json
PATH="${TOOLS_DIR}:${PATH}" jq '.key' data.json

# Forbidden: do not install any tool with apt/yum/opkg/pip
```

---

## 8. About Entware (For Awareness, Not Proactively Recommended)

Entware is a third-party package manager on QNAP (installed as a QPKG). Once installed, you can use `opkg install` to install Linux tools.

**Know about it, but restrict its use:**
- After Entware is installed the `opkg` command works, but only use it when you fully understand the risks
- Packages installed by `opkg install` are isolated from the QTS system and installed under `/opt/`, which generally does not affect system stability
- **Do not use it for qnap-agent's own dependencies** (qnap-agent uses static binaries in the tools/ directory)

```sh
# Check whether Entware is installed
ls /opt/bin/opkg 2>/dev/null
QPKG_ROOT=$(/sbin/getcfg Entware Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "Entware: ${QPKG_ROOT}"
```

---

## 9. Viewing Logs

```sh
# System logs
tail -100 /var/log/messages
grep -iE 'error|fail|warn|critical' /var/log/messages | tail -50
dmesg | grep -iE 'error|fail|I/O' | tail -20

# qnap-agent logs
tail -50 "${QPKG_ROOT}/log/watchdog.log" 2>/dev/null
tail -50 "${QPKG_ROOT}/log/qnap-agent.log" 2>/dev/null
cat /var/log/qnap-agent-init.log 2>/dev/null | head -100

# QPKG install logs
cat /var/log/qpkg*.log 2>/dev/null | tail -50
```

---

## 10. crontab Persistence (QTS-Specific Rules)
# Using this is generally not recommended; prefer the agent's built-in cron tool

```sh
# Correct way to write (persistent)
echo "0 2 * * * ${QPKG_ROOT}/scripts/daily_task.sh" >> /etc/config/crontab

# Activate (required, otherwise the cron daemon does not read the new configuration)
crontab /etc/config/crontab
/etc/init.d/crond.sh restart

# Wrong way to write (lost after reboot)
# crontab -e   ← on some QTS versions this writes to memory and is lost on reboot

# Verify it took effect
crontab -l | grep task
```

---

## 11. Prohibited Actions

- **Never install system packages** (apt/yum/opkg/pip/npm/gem)
- **Never modify system users** (passwd/useradd/usermod)
- **Never flush the firewall** (iptables -F)
- **Never write files in system directories such as /bin, /sbin, /usr**
- **Do not operate QTS as if it were Ubuntu/Debian/CentOS**
- **Always write scripts in POSIX sh syntax** (compatible with BusyBox ash)
- **Do not store important data in RAM disk locations** (/root, /tmp, the non-configuration parts of /var)

---

## 11. Installing a QPKG from the Command Line

When you need to install a QPKG that is not listed in the App Center, you can install it from the command line:

```sh
# Method 1: run the .qpkg file directly (recommended)
sh /share/Public/PackageName_1.0.0_x86_64.qpkg

# Success marker (shown at the end of the log):
# [App Center] Installed <PackageName> 1.0.0 in /share/CACHEDEV1_DATA/.qpkg/<PackageName>

# Method 2: through the system installer (alternative)
/usr/sbin/qpkg_cli --install /share/Public/PackageName.qpkg

# Clean up the installer after installation
rm -f /share/Public/PackageName.qpkg
```

**Prerequisites:**
- App Center → Settings (gear icon) → allow installing apps without a digital signature
- The installer must be under `/share/` (outside the RAM disk), otherwise the file cannot be found after a reboot

**Check the installation result:**
```sh
/sbin/getcfg <PackageName> Install_Path -f /etc/config/qpkg.conf
/sbin/getcfg <PackageName> Enable -f /etc/config/qpkg.conf
```

---

## 12. Apache Web Server (Built into QTS) Configuration

QTS has a built-in Apache web server (enabled through the "Web Server" feature) that can host web apps.

### 12.1 Key paths

```sh
# Virtual host user configuration file (generated automatically after adding a vhost in the GUI)
cat /etc/config/apache/extra/httpd-vhosts-user.conf

# Web root directory
ls /share/Web/

# Reload the web server configuration (run after changing a vhost)
/etc/init.d/Qthttpd.sh reload

# Restart the web server
/etc/init.d/Qthttpd.sh restart
```

### 12.2 vhost configuration structure

```text
Control Panel → Applications → Web Server → Virtual Host → Create Virtual Host:
- Hostname: blog.nas.local
- Directory: /share/Web/myapp
- Protocol: HTTP / HTTPS
- Port: 80 / 443
```

After the GUI operation, the configuration is written to `/etc/config/apache/extra/httpd-vhosts-user.conf`. Example content:

```apache
<VirtualHost *:80>
    ServerName blog.nas.local
    DocumentRoot "/share/Web/myapp"
    <Directory "/share/Web/myapp">
        Options FollowSymLinks MultiViews
        AllowOverride All
        Require all granted
    </Directory>
</VirtualHost>
```

### 12.3 Let's Encrypt SSL certificate

```text
Control Panel → Security → SSL Certificate & Private Key → Get certificate from Let's Encrypt
(Requires: a valid domain name already in place + the domain pointing to the NAS's public IP)

Combined with myQNAPcloud's DDNS feature, the IP can be updated automatically.
```

**Note:** Modifying the vhost configuration file is a gray-area operation. Prefer doing it through the GUI, and run `Qthttpd.sh reload` after any change.
