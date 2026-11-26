---
name: qnap-plugins
description: Guide to third-party QPKG plugins on QNAP QTS, covering installation, diagnosis, and troubleshooting for ZeroTier, OpenList, NPS, and GoCron, plus general QPKG structure knowledge.
---

# QNAP Third-Party Plugin Management

> Scope: third-party QPKG plugins on QTS 5.x
> Use cases: ZeroTier networking, multi-cloud-drive mounting, NAT traversal, scheduled task management

---

## 1. General QPKG Structure and Operating Conventions

### 1.1 How QPKG Works

Every installed QPKG records key fields in `/etc/config/qpkg.conf`:

```ini
[AppName]
Enable = TRUE
Version = 1.0.0
Install_Path = /share/CACHEDEV1_DATA/.qpkg/AppName
```

**Getting an app's install path dynamically (standard form):**

```sh
# Method 1: use getcfg directly (simplest)
QPKG_ROOT=$(/sbin/getcfg <AppName> Install_Path -f /etc/config/qpkg.conf)

# Method 2: sed parsing (more robust, does not depend on the getcfg path)
QPKG_NAME="<AppName>"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)

# Verify
echo "Install path: ${QPKG_ROOT}"
ls "${QPKG_ROOT}"
```

### 1.2 Standard QPKG Service Control

```sh
# Standard start/stop/restart (works for all QPKGs)
${QPKG_ROOT}/<AppName>.sh start
${QPKG_ROOT}/<AppName>.sh stop
${QPKG_ROOT}/<AppName>.sh restart

# Or via the symlink in init.d
/etc/init.d/<AppName>.sh start

# Check whether it is enabled
/sbin/getcfg <AppName> Enable -u -d FALSE -f /etc/config/qpkg.conf
```

### 1.3 Looking Up Common QPKG System Directories

```sh
# Look up default shared folder names
/sbin/getcfg SHARE_DEF defVolMP    -f /etc/config/def_share.info   # main storage mount point
/sbin/getcfg SHARE_DEF defWeb      -d Qweb -f /etc/config/def_share.info      # Web directory
/sbin/getcfg SHARE_DEF defDownload -d Qdownload -f /etc/config/def_share.info # download directory
/sbin/getcfg SHARE_DEF defMultimedia -d Qmultimedia -f /etc/config/def_share.info # multimedia directory
```

### 1.4 QPKG PID File Convention

```sh
# Standard PID file location
PIDF=/var/run/<app_name>.pid

# Check whether the process is running
[ -f "${PIDF}" ] && kill -0 "$(cat "${PIDF}")" 2>/dev/null && echo "Running" || echo "Stopped"
```

---

## 2. ZeroTier Plugin (qnap-zerotier)

ZeroTier is a remote-site networking tool that connects multiple network devices into one virtual LAN, so all services can be reached across regions by internal IP. Similar to Tailscale, it supports NAT traversal and needs no port forwarding.

### 2.1 Choosing an Installation Method

**Option A — QPKG plugin (recommended, with WebUI):**

> **qnap-zerotier** is a ZeroTier QPKG plugin customized for QNAP. It provides a full WebUI for managing network join/leave, status viewing, and allow-list configuration, with no command line needed.

```text
Download: https://github.com/iranee/qnap-zerotier/releases
Install: App Center → Install Manually → upload the .qpkg file
```

**Option B — Docker container (recommended when native ZeroTier on QTS 5.x is unstable):**

From QTS 5.0.1 onward, the official ZeroTier QPKG has kernel compatibility problems (especially the `zerotier-cli leave` command hanging until timeout). The Docker approach is more stable:

```yaml
# Before installing: you must first install QVPN from App Center to load the TUN kernel driver
# Without QVPN → /dev/net/tun does not exist → ZeroTier cannot start

services:
  zerotier:
    image: zyclonite/zerotier:latest
    container_name: zerotier-one
    network_mode: host
    restart: unless-stopped
    volumes:
      - /share/zerotier/data:/var/lib/zerotier-one
    devices:
      - /dev/net/tun:/dev/net/tun
    cap_add:
      - NET_ADMIN
      - SYS_ADMIN
```

```sh
# Join a network
docker exec zerotier-one zerotier-cli join <network-ID>

# Or join through a pre-seeded config file (joins automatically after the container restarts)
mkdir -p /share/zerotier/data/networks.d
touch /share/zerotier/data/networks.d/<network-ID>.conf
```

### 2.2 Diagnosing ZeroTier Network Status

**View via the QPKG WebUI (qnap-zerotier plugin):**
Open the plugin management UI to see network status, node information, and join/leave actions.

**View via the command line (Docker mode):**

```sh
# View node information
docker exec zerotier-one zerotier-cli info

# View all joined networks
docker exec zerotier-one zerotier-cli listnetworks

# View all peer nodes
docker exec zerotier-one zerotier-cli listpeers

# Join a network
docker exec zerotier-one zerotier-cli join <network-ID>

# Leave a network (note: this command may time out in native mode on QTS 5.x; Docker mode does not have this problem)
docker exec zerotier-one zerotier-cli leave <network-ID>
```

### 2.3 ZeroTier Network Status Codes

| Status code | Meaning | How to handle |
|---|---|---|
| `OK` ✅ | Joined successfully, running normally | Normal |
| `REQUESTING_CONFIGURATION` ⌛ | Requesting configuration, waiting for the connection to be established | Wait; it usually becomes OK within a few dozen seconds |
| `AUTHORIZING` ⌛ | Waiting for the network administrator to approve at my.zerotier.com | Log in to the management console and authorize the node |
| `ACCESS_DENIED` 🚫 | Node rejected, not authorized by the administrator | Tick the node as allowed in the console |
| `NOT_FOUND` 🚫 | The network ID does not exist or was deleted | Confirm the network ID is correct |

### 2.4 ZeroTier vs Tailscale Selection Advice

| | ZeroTier | Tailscale |
|---|---|---|
| Free quota | 25 devices | 100 devices (personal plan) |
| Self-hosted control plane | Supported (build your own Moon node) | Requires third-party Headscale |
| QNAP plugin support | qnap-zerotier QPKG (with WebUI) | Official App Center plugin |
| Traversal ability | Strong, supports Moon relays | Stronger, DERP relay network distributed globally |
| Management UI | my.zerotier.com console | tailscale.com console |
| LAN route advertisement | Supported (manually configured routes) | Supported (Subnet Router) |

**Selection advice:**
- Want a WebUI and have few devices: prefer the **qnap-zerotier QPKG**
- Want zero-configuration, works out of the box: **Tailscale** (install from App Center)
- Many devices, or want a self-hosted control plane: **ZeroTier + Moon**
- When the ZeroTier QPKG is unstable: switch to Docker mode

### 2.5 New Features in qnap-zerotier Plugin v1.14.0

The latest version supports the following network options (configurable in the WebUI):
- **Allow Managed**: allow ZeroTier to manage IP addresses (on by default)
- **Allow DNS**: allow ZeroTier to push DNS configuration
- **Allow Default**: allow ZeroTier to take over the default route (access the entire network)
- **Allow Global**: allow ZeroTier to manage global/public routes

### 2.6 Troubleshooting a Missing TUN Driver

```sh
# Check the TUN module
ls -la /dev/net/tun
lsmod | grep tun

# Load TUN manually (temporary only, lost after reboot); it can be added to a startup script
modprobe tun

# Permanent fix: install the QVPN QPKG (it loads TUN automatically at boot)
# App Center → search for QVPN → install
```

---

## 3. OpenList WebDAV Multi-Cloud-Drive Mounting (qnap-openlist-webdav)

Mounts multiple cloud drives such as Aliyun Drive, Quark, Baidu Netdisk, and Google Drive onto the NAS over the WebDAV protocol for unified management.

### 3.1 Prerequisites

```text
Control Panel → Applications → Web Server → ☑️ Enable Web Server
Keep the default port 80 (do not change it)
```

```sh
# Verify the Web server status
/etc/init.d/Qthttpd status 2>/dev/null || \
    ss -tlnp | grep ':80'
```

### 3.2 Diagnosis

```sh
QPKG_ROOT=$(/sbin/getcfg openlist Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "openlist path: ${QPKG_ROOT}"
ls "${QPKG_ROOT}"

# Service status
ss -tlnp | grep ':5244'   # openlist default port
```

### 3.3 Common Problems

**Forgot the password:**
```sh
# Reset the password from the command line
QPKG_ROOT=$(/sbin/getcfg openlist Install_Path -f /etc/config/qpkg.conf)
"${QPKG_ROOT}/openlist" admin set <new-password>

# Initial default credentials: admin / 123456
```

**Notes on mounting WebDAV in HBS3:**
- The mount name must be in English (Chinese names cause the mount to fail)
- You cannot mount the `/dav/` root; a specific cloud drive path must be given
- Example: the mount path format for Aliyun Drive: `/dav/aliyundrive`

---

## 4. NPS NAT Traversal Client (qnap-nps)

NPS is a lightweight NAT traversal proxy supporting TCP/UDP forwarding, HTTP proxy, SOCKS5, and P2P. It is suited to exposing QNAP internal services through a public server.

### 4.1 Prerequisites

```text
Control Panel → Applications → Web Server → Enable
```

### 4.2 Diagnosis

```sh
QPKG_ROOT=$(/sbin/getcfg nps Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "nps path: ${QPKG_ROOT}"

# Check connection status
ss -tnp | grep npc
tail -30 "${QPKG_ROOT}/logs/npc.log" 2>/dev/null
```

**Usage notes:**
- The NPS client (npc) runs on the QNAP and connects to the remote NPS server (nps)
- The server must run on a machine with a public IP
- Suited to exposing specific QNAP service ports when there is no public IP

---

## 5. GoCron Scheduled Tasks (qnap-gocron)

An enhanced replacement for the QNAP Crontab. It provides a WebUI for managing multiple scheduled tasks and supports task dependencies, multi-master/slave high availability, and log viewing.

### 5.1 Choosing an Installation Version

| Version | Database | Use case |
|---|---|---|
| `gocron_*_Sqlite3.qpkg` | SQLite3 | First install, works right away, recommended |
| `gocron_*_MySQL.qpkg` | MySQL/MariaDB | A MySQL database already exists, upgrade install |

Prerequisite for the MySQL version:
```text
Control Panel → Applications → MariaDB5 (formerly the MySQL service) → Enable
```

### 5.2 Default Credentials

- Initial account: admin
- Initial password: 123456

```sh
QPKG_ROOT=$(/sbin/getcfg gocron Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "gocron path: ${QPKG_ROOT}"
ss -tlnp | grep ':5920'   # gocron default WebUI port
```

---

## 6. QPKG Extraction and Analysis (extract_qdk.sh)

Analyze the internal structure of an existing QPKG installer, to learn how other apps are packaged.

### 6.1 Usage

```sh
# Extract command
./extract_qdk.sh extract <foldername> <pkgname>

# Parameters:
#   extract     subcommand, performs the extraction
#   foldername  name or path of the output folder (a qpkg_content/ subdirectory is created under it)
#   pkgname     file name of the .qpkg to extract

# Example: extract alist_3.28.0_x86_64.qpkg into the alist/ directory
./extract_qdk.sh extract alist alist_3.28.0_x86_64.qpkg

# Structure of the extracted result:
#   alist/qpkg_content/          ← control files (qpkg.cfg, qinstall.sh, package_routines, etc.)
#   alist/qpkg_content/data/     ← the app's actual files
#   alist/qpkg_content/data.tar.gz (or .7z) ← original archive of the data package
#   alist/head                   ← QPKG header script
#   alist/tail                   ← QPKG trailing signature area
```

### 6.2 Repack Command

```sh
# Repack after modifying files
./extract_qdk.sh pack <foldername> <pkgname>

# Note: repacking requires the signing certificate files sign.crt and sign.key in the current directory
```

### 6.3 Full Script Contents

Save the following script as `extract_qdk.sh` and make it executable (`chmod +x extract_qdk.sh`):

```bash
#!/bin/bash

SIGN_CERT=sign.crt
SIGN_KEY=sign.key

PREFIX=qpkg_workspace
EXTRACT_PATH=qpkg_content

len_to_binary() {
        len=$1
        byte4="\\`printf 'x%02x' $((len%256))`"
        len=$((len/256))
        byte3="\\`printf 'x%02x' $((len%256))`"
        len=$((len/256))
        byte2="\\`printf 'x%02x' $((len%256))`"
        len=$((len/256))
        byte1="\\`printf 'x%02x' $((len%256))`"
        printf "$byte1$byte2$byte3$byte4"
}

get_offset() {
        offsets="$(/bin/sed -n '1,/^exit 1/{
s/^script_len=\([0-9]*\).*$/\1/p
s/^offset.*script_len[^0-9]*\([0-9]*\).*$/\1/p
s/^offset.*offset[^0-9]*\([0-9]*\).*$/\1/p
/^exit 1/q
}' "${QPKG}")"
        script_len=`echo $offsets|cut -f 1 -d " "`
        raw_offset1=`echo $offsets|cut -f 2 -d " "`
        raw_offset2=`echo $offsets|cut -f 3 -d " "`
        offset1=$((script_len+raw_offset1))
        offset2=$((offset1+raw_offset2))
}

extract_qdk() {
        mkdir -p $PREFIX/$EXTRACT_PATH
        get_offset
        echo $script_len $raw_offset1 $raw_offset2 $offset1 $offset2
        echo $(((raw_offset2+1024)/1024))
        dd if=$QPKG bs=$script_len count=1 > $PREFIX/head
        if grep data.tar.7z  $PREFIX/head >/dev/null; then
                is7z=1
        fi
        dd if=$QPKG bs=$script_len skip=1 |/bin/tar -xO | /bin/tar -xzv -C  $PREFIX/$EXTRACT_PATH
        dd if=$QPKG bs=$offset1 skip=1 | /bin/cat | /bin/dd bs=1024 of=$PREFIX/$EXTRACT_PATH/data.tar.gz
        busybox truncate -s $raw_offset2 $PREFIX/$EXTRACT_PATH/data.tar.gz

        mkdir $PREFIX/$EXTRACT_PATH/data
        if [ "$is7z" == "1" ]; then
                mv $PREFIX/$EXTRACT_PATH/data.tar.gz $PREFIX/$EXTRACT_PATH/data.tar.7z
                7z x -so $PREFIX/$EXTRACT_PATH/data.tar.7z | tar x -C $PREFIX/$EXTRACT_PATH/data
        else
                tar xf $PREFIX/$EXTRACT_PATH/data.tar.gz -C $PREFIX/$EXTRACT_PATH/data
        fi

        tail -c 100 $QPKG> $PREFIX/tail
}

pack_qdk() {
        # control.tar.gz
        tar czf $PREFIX/control.tar.gz -C $PREFIX/$EXTRACT_PATH built_info package_routines  qinstall.sh  qpkg.cfg
        tar cf $PREFIX/control.tar -C $PREFIX control.tar.gz
        new_offset1=`stat -c "%s" $PREFIX/control.tar`
        new_offset2=`stat -c "%s" $PREFIX/$EXTRACT_PATH/data.tar.gz`
# update control.tar offset
        sed -i "s/^\(.*script_len \+ \)$raw_offset1\(.*\)\$/\1$new_offset1\2/g" $PREFIX/head
# update data.tar.gz offset
# assume the longest number will not expect confict.
        sed -i "s/^\(.*\)$raw_offset2\(.*\)\$/\1$new_offset2\2/g" $PREFIX/head
# update /bin/dd bs=1024 count=
        bcount=$(((new_offset2+1024)/1024))
        sed -i "s/^\(.*bs=1024 count=\)[0-9]*\(.*\)\$/\1$bcount\2/g" $PREFIX/head

# update script_len
        script_len=`stat -c "%s" $PREFIX/head`
        sed -i "s/^script_len=.*\$/script_len=$script_len/g" $PREFIX/head

# assemble
        cat $PREFIX/head $PREFIX/control.tar $PREFIX/$EXTRACT_PATH/data.tar.gz > $PREFIX/qpkg.bin

# sign
        openssl sha1 -binary $PREFIX/qpkg.bin | openssl cms -sign  -nodetach -binary -signer $SIGN_CERT -inkey $SIGN_KEY > $PREFIX/qpkg.bin.sign

 # tail
        sign_len=`stat -c "%s" $PREFIX/qpkg.bin.sign`
        echo -n "QDK" >> $PREFIX/qpkg.bin
        printf "\xFE" >> $PREFIX/qpkg.bin
        len_to_binary $sign_len >> $PREFIX/qpkg.bin
        cat $PREFIX/qpkg.bin.sign >> $PREFIX/qpkg.bin
        printf "\xFF" >> $PREFIX/qpkg.bin
        cat $PREFIX/tail >> $PREFIX/qpkg.bin
 # update encrypt
        fullsize=`stat -c "%s" $PREFIX/qpkg.bin`
        encrypt=$((fullsize * 3589 + 1000000000))
        echo -n "$encrypt" | dd of=$PREFIX/qpkg.bin seek=$((fullsize-60)) bs=1 conv=notrunc
        mv $PREFIX/qpkg.bin $PREFIX/$QPKG

}

usage() {
        echo "Usage:"
        echo "$0 extract foldername pkgname             extract package to foldername"
        echo "$0 pack foldername pkgname                pack files under folder to foldername"
        exit 1
}

if [ "$#" -eq "2" ]; then
        usage
fi

PREFIX="$2"
QPKG=$3

case "$1" in
        extract)
                extract_qdk
                ;;
        pack)
                pack_qdk
                echo "please find it in $PREFIX/$QPKG"
                ;;
        *)
                usage
esac
```

### 6.4 QPKG Internal Structure

| Region | Contents |
|---|---|
| Header script (`head`) | Shell install script, containing the offset variables `script_len`, `offset1`, `offset2` |
| `control.tar` | Control file archive: `qpkg.cfg`, `qinstall.sh`, `package_routines`, `built_info` |
| `data.tar.gz` / `data.tar.7z` | The app's actual files |
| Trailing signature (`tail`) | QDK signature area, containing the `openssl cms` digital signature |

---

## 7. QuMagie Face Data Backup

Starting with QuMagie v2.4.0, backup and restore of face-recognition metadata is supported. The backup works by exporting each image/video's metadata (albums, tags, face information, etc.) to a separate JSON file, stored in the hidden directory `.@__thumb/` under the photo's directory, with the same name as the photo and the suffix `.json`.

> **Note:** QTS 5.0 and above no longer support restoring face data by backing up the MySQL `S01` database. After a system upgrade the data is re-indexed automatically and lost, so the new backup mechanism of v2.4.0 must be used.

### 7.1 About the qm_export Tool

`qm_export` is a CLI tool bundled in the QuMagie install directory. Its path:

```sh
# Locate the QuMagie install path
QPKG_ROOT=$(/sbin/getcfg QuMagie Install_Path -f /etc/config/qpkg.conf)
echo "QuMagie install path: ${QPKG_ROOT}"

# Full path of qm_export
QM_EXPORT="${QPKG_ROOT}/v2.4.0/cli/qm_export"
ls -la "${QM_EXPORT}"
```

### 7.2 How qm_export Is Invoked

The `qumagie-backup.sh` script wraps the `qm_export` call as follows (extracted from the original blog post):

```sh
#!/bin/sh

# ── Configuration (change the following four items) ──────────────────────────────────────────
export_type="metadata"
# Allowed values:
#   metadata  export metadata only (albums, tags, people, etc.), without the original files
#   full      export media files + metadata (larger)

target_folder="Backup/Photo Backup/QuMagie"
# Backup target path, relative to /share/; do not add the /share/ prefix

uname="admin"
# User name that runs the backup; an administrator can back up other users' data

password=""
# Optional password suffix:
#   empty  → the actual password is the system default qnapqnap
#   123456 → the actual password is qnapqnap123456
# ─────────────────────────────────────────────────────────────────────

QPKG_ROOT=$(/sbin/getcfg QuMagie Install_Path -f /etc/config/qpkg.conf)
QM_EXPORT="${QPKG_ROOT}/v2.4.0/cli/qm_export"

"${QM_EXPORT}" \
    --type "${export_type}" \
    --target "/share/${target_folder}" \
    --user "${uname}" \
    --password "qnapqnap${password}"
```

### 7.3 Usage Steps

```sh
# 1. Download or create the script and make it executable
chmod 0755 /share/scripts/qumagie-backup.sh

# 2. Edit the script and configure export_type / target_folder / uname / password

# 3. Run it manually to test
/share/scripts/qumagie-backup.sh

# 4. Combine with GoCron or the system crontab for scheduled automatic backups
# Add a task in the GoCron WebUI, with the full script path as the command
```

### 7.4 Backup Output

After the export finishes, the JSON files are written to the hidden `.@__thumb/` directory in each photo's directory:

```bash
/share/Photo/
└── Family Photos/
    ├── 01.jpg
    └── .@__thumb/
        └── 01.jpg.json    ← metadata backup file
```

The JSON file contains the fields: `MediaType`, `Path`, the face array `Faces` (with name, coordinates, GroupId), the album array `Albums`, the tags `Objects`, the `Qtag` version marker, and so on.

### 7.5 Restore

Run the restore from the QuMagie WebUI (currently it can only be triggered manually from the web interface); the system reads the JSON files in the `.@__thumb/` directory to rebuild the face-recognition data.

### 7.6 Related Diagnostic Commands

```sh
# Confirm that qm_export exists and is executable
QPKG_ROOT=$(/sbin/getcfg QuMagie Install_Path -f /etc/config/qpkg.conf)
ls -la "${QPKG_ROOT}/v2.4.0/cli/qm_export"

# Find the generated JSON backup files
find /share/Photo -name "*.json" -path "*/.@__thumb/*" 2>/dev/null | head -20

# Count the JSON backup files
find /share/Photo -name "*.json" -path "*/.@__thumb/*" 2>/dev/null | wc -l
```

---

## 8. General Plugin Troubleshooting Flow

```sh
# 1. Confirm the plugin is installed
/sbin/getcfg <plugin-name> Install_Path -f /etc/config/qpkg.conf

# 2. Confirm the plugin is enabled
/sbin/getcfg <plugin-name> Enable -f /etc/config/qpkg.conf

# 3. Get the install path
QPKG_ROOT=$(/sbin/getcfg <plugin-name> Install_Path -f /etc/config/qpkg.conf)

# 4. Read the startup script to understand the service structure
ls "${QPKG_ROOT}"/*.sh 2>/dev/null
cat "${QPKG_ROOT}"/<plugin-name>.sh 2>/dev/null | head -50

# 5. View the logs
ls "${QPKG_ROOT}"/log/ 2>/dev/null
ls "${QPKG_ROOT}"/logs/ 2>/dev/null
tail -50 "${QPKG_ROOT}"/log/*.log 2>/dev/null | head -80

# 6. Check whether the port is listening
ss -tlnp | grep <port-number>

# 7. View the system log
grep -i "<plugin-name>" /var/log/messages | tail -20
```

---

## 9. Safety Requirements

- Reading plugin configuration and logs: read-only, no confirmation needed
- Starting/stopping a plugin: inform the user
- Modifying plugin configuration files: must confirm
- Do not write into other QPKG directories (only the qnap-agent's own directory)
