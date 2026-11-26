---
name: qnap-quirks
description: QTS-specific traps and pitfalls (RAM disk architecture, file persistence rules, crontab persistence, SSH key storage, CS3 path conventions, QuTS hero differences). Required reading when you hit problems like "lost after reboot", "file disappeared", or "write has no effect".
---

# QTS-Specific Traps and Pitfalls

> These are the places where it is easiest to go wrong, and the problems hardest to find by intuition.

---

## 1. [Most Important] The QTS Root Directory Is a RAM Disk and Is Wiped on Reboot

### 1.1 QTS Storage Hierarchy (Must Understand)

```text
/             ← RAM disk (16-400MB) → everything is wiped on reboot!
/tmp/         ← tmpfs (memory) → wiped on reboot
/dev/shm      ← tmpfs (memory) → wiped on reboot
/root/        ← on the RAM disk → wiped on reboot!
/var/         ← mostly on the RAM disk → wiped on reboot!
/var/log/     ← partly persistent, partly not (varies by model)
/etc/         ← mostly on the RAM disk, partly persisted via /etc/config

# ↓ Below is persistent storage ↓
/etc/config/  ← persistent (lives on /mnt/HDA_ROOT or the flash partition)
/mnt/HDA_ROOT/← persistent system partition (contains the /etc/config contents)
/mnt/ext/     ← extended system partition (about 350-500MB)
/share/       ← user data (on HDD/SSD) → fully persistent
```

**Consequence**: anything written to locations such as `/root/.bashrc`, `/var/run/` (PID files), and `/etc/hosts` (non-symlink version) disappears after a reboot.

**How to verify**:
```sh
df -h | head -20
# Look at the "/" mount point; if it is none/ramdisk/tmpfs, it is a memory disk
# Example of normal output:
# Filesystem   Size  Used Avail Use% Mounted on
# none         400M  127M  273M  32% /            ← RAM disk
# tmpfs         64M    1M   63M   2% /tmp
# /dev/md9     494M  128M  366M  26% /mnt/HDA_ROOT ← persistent system area
```

### 1.2 Summary of Common "Lost After Reboot" Problems

| Operation | Kept after reboot? | Correct approach |
|---|---|---|
| Writing to `/root/.bashrc` | ❌ Not kept | Write to `/etc/config/profile` or a startup script |
| Writing to `/etc/hosts` | ❌ Not kept (some models) | Change it through the QTS GUI, or write an autorun |
| Writing to `/var/run/*.pid` | ❌ Not kept | Normal; PID files are temporary by nature |
| Creating symlinks under `/opt/` | ❌ Not kept | Recreate them in the QPKG startup script |
| Editing with `crontab -e` | ❌ Not kept (in some cases) | See the crontab section below |
| Files under `/etc/config/` | ✅ Kept | Put configuration here |
| Files under `/share/` | ✅ Kept | Put data here |
| Files under `${QPKG_ROOT}/` | ✅ Kept (on /share/) | Put plugin data here |

### 1.3 /mnt/ext/ Partition Full (Another Common Error)

```sh
# /mnt/ext is the extended system partition (about 350-500MB), holding QPKG binaries and libraries
df -h | grep ext
# Example:
# /dev/md13  417M  402M  15M  97% /mnt/ext   ← almost full!

# Find large files in /mnt/ext
du -sh /mnt/ext/*/ 2>/dev/null | sort -rh | head -20
```

Common cause of a full `/mnt/ext`: too many QPKG apps installed (especially large QPKGs such as Python libraries).
Fix: uninstall QPKGs you do not need, or move the QPKG install location to the `/share/` partition through the QTS GUI.

---

## 2. RAM Disk Full (ramdisk full)

### 2.1 Recognizing the Symptoms

```sh
df -h | grep ' /$'
# If you see 100% usage, the ramdisk is full

# Error shown after logging in to the QTS interface:
# "The device has insufficient system storage: RAMDisk (/ or /tmp)"
```

### 2.2 Troubleshooting Steps

```sh
# Step 1: Confirm which directory is full
df -h | head -15

# Step 2: Find large directories
du -sh /*/ 2>/dev/null | sort -rh | head -20
du -sh /var/*/ 2>/dev/null | sort -rh | head -20

# Step 3: Find processes writing to the ramdisk
lsof / 2>/dev/null | grep -v '/share' | awk '{print $1}' | sort | uniq -c | sort -rn | head -10

# Step 4: Check the system log for clues
grep -i 'ramdisk\|no space\|cannot write\|write error' /var/log/messages | tail -20
```

### 2.3 Common Causes

| Cause | Signs | How to handle |
|---|---|---|
| Media thumbnail generation (Photo Station / Multimedia Console) | High CPU at the same time, many thumbnail processes | Recovers automatically when done; or temporarily disable thumbnails |
| A QPKG writing temporary files to / | Appears only after a specific app starts | Disable QPKGs one by one to locate it, or check the QPKG path configuration |
| Docker container logs with no size limit | Fills up more the longer the container runs | Limit the container log size (see docker-skill) |
| Samba lock files piling up | Lots of files under `/var/samba/` | Restart smbd, `/etc/init.d/smbd restart` |
| QNAP CloudLink cache leak | While CloudLink is running | Update CloudLink, or disable it and restart |

### 2.4 Temporary Mitigation (Without Rebooting)

```sh
# Clean up Samba temporary files
rm -f /var/samba/private/*.tdb /var/samba/private/*.ldb 2>/dev/null

# Clean up stale PID files
find /var/run -name "*.pid" -mtime +1 2>/dev/null | head -10
# Careful: confirm the process is not running before deleting

# Find caches that are safe to delete
find /tmp -name "*.cache" -mtime +1 2>/dev/null | head -10
```

**Root fix**: reboot the NAS, then find out which QPKG is causing the leak and disable or update it.

---

## 3. The Correct Way to Persist crontab

### 3.1 The QTS crontab Trap

On some QTS versions, the `crontab -e` command edits an in-memory crontab, which is **lost after a reboot**.

### 3.2 The Correct Persistence Method

```sh
# /etc/config/crontab is the persistent crontab file
# Edit this file directly

# View the current crontab
cat /etc/config/crontab

# Add a scheduled task (e.g. run a script at 2 AM every day)
echo "0 2 * * * /share/scripts/my_task.sh > /tmp/my_task.log 2>&1" >> /etc/config/crontab

# Activate (required, otherwise cron will not read the new configuration)
crontab /etc/config/crontab
/etc/init.d/crond.sh restart

# Verify it took effect
crontab -l | grep my_task
```

**Important**:
- The script path must be under `/share/` (outside the RAM disk), otherwise the script disappears after a reboot
- Log paths should also be under `/share/` or `${QPKG_ROOT}/log/`
- After every change to `/etc/config/crontab` you must run `crontab /etc/config/crontab` to activate it

---

## 4. autorun.sh Startup Script (Persistent Custom Startup Tasks)

QTS supports running a custom script after every system boot; the path varies by model.

### 4.1 Configuration Method (Newer Models, QTS 4.x+)

```sh
# Step 1: Mount the flash/config partition
BOOT_PD=$(/sbin/hal_app --get_boot_pd port_id=0 2>/dev/null)
if [ -n "${BOOT_PD}" ]; then
    mount "${BOOT_PD}6" /tmp/config 2>/dev/null || true
fi

# Step 2: Create or edit autorun.sh
cat >> /tmp/config/autorun.sh << 'AUTORUN_EOF'
#!/bin/sh
# Add the commands to run at startup here
# For example: load the tun module
modprobe tun 2>/dev/null
# For example: create a symlink
ln -sf /share/scripts/mytool /usr/local/bin/mytool
AUTORUN_EOF

chmod +x /tmp/config/autorun.sh

# Step 3: Unmount the partition
umount /tmp/config 2>/dev/null || true

echo "autorun.sh is configured and takes effect at the next reboot"
```

**Note**: The flash partition number may differ between models (the above uses `port_id=0`). Check the documentation to confirm the model first.

### 4.2 Alternative Without autorun.sh

The QPKG plugin startup script (`${QPKG_ROOT}/<AppName>.sh start`) runs automatically when QTS starts.  
If you need a persistent startup task, **the safest approach is to put the task into the QPKG's start logic**, with no need to modify autorun.sh.

---

## 5. SSH Key Persistence

```sh
# In QTS, ~/.ssh is actually a symlink to /etc/config/ssh/
ls -la ~/.ssh
# Output: lrwxrwxrwx 1 admin administrators 15 ... .ssh -> /etc/config/ssh/

# So the path of the authorized_keys file is:
cat /etc/config/ssh/authorized_keys

# Add a public key (persistent, kept after reboot)
echo "ssh-rsa AAAA... user@host" >> /etc/config/ssh/authorized_keys
chmod 600 /etc/config/ssh/authorized_keys
```

---

## 6. Container Station 3 Path Conventions (Verified by GitHub Projects)

### 6.1 CS3 Compose File Storage Path

```sh
# The path where CS3 stores all user Compose projects:
/share/Container/container-station-data/application/

# Directory structure of each project (Application):
/share/Container/container-station-data/application/<project-name>/
├── docker-compose.yml   # Compose configuration file
└── qnap.json           # QNAP metadata (do not modify by hand)

# List all CS3 Compose projects
ls /share/Container/container-station-data/application/ 2>/dev/null

# View a project's compose configuration
cat /share/Container/container-station-data/application/<project-name>/docker-compose.yml
```

### 6.2 Important: The Trap of Editing Compose Files Outside CS3

**Phenomenon**: After editing `docker-compose.yml` outside the CS3 GUI, the CS3 interface shows the project as "Invalid", and from then on it can only be edited externally, not through the CS3 GUI.

**Conclusion**:
- Either manage everything through the CS3 GUI
- Or manage everything through SSH + `docker compose` commands
- Do not mix the two (it makes the GUI show "Invalid", although the service keeps running normally)

### 6.3 The Two Built-In Docker Instances in CS3

```sh
# CS3 has two Docker layers:
# 1. system-docker (internal system layer, used by QNAP itself)
QPKG_ROOT=$(/sbin/getcfg container-station Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
ls "${QPKG_ROOT}/bin/" | grep docker
# Output: system-docker, system-docker-compose, docker (symlink)

# 2. docker (exposed to users)
# Accessed through /var/run/docker.sock; this is the Docker that CS3 wraps and provides to users

# Do not mix system-docker and docker to manage the same container!
```

### 6.4 Docker Command Not Found in SSH (After a CS3 Upgrade)

```sh
# The CS3 install path contains the docker binary, but PATH may not include it
QPKG_ROOT=$(/sbin/getcfg container-station Install_Path -f /etc/config/qpkg.conf 2>/dev/null)

# Check where docker is
ls "${QPKG_ROOT}/bin/docker" 2>/dev/null
ls "${QPKG_ROOT}/usr/local/lib/docker/cli-plugins/" 2>/dev/null

# Temporarily add to PATH (valid for the current SSH session)
export PATH="${QPKG_ROOT}/bin:${QPKG_ROOT}/usr/local/lib/docker/cli-plugins:${PATH}"

# Verify
docker version
docker compose version

# Persist (write to /etc/config/profile or export at QPKG startup)
```

---

## 7. Storage Path Differences Between QuTS hero and QTS

QuTS hero (the ZFS edition, used on high-end models) differs from regular QTS in important ways in its storage paths.

```sh
# Detect the current system type
cat /etc/os-release | grep NAME
# QTS: NAME="QTS"
# QuTS hero: NAME="QuTS hero"

# Dynamically detect the main storage pool path (recommended form)
if [ -d "/share/ZFS530_DATA" ]; then
    MAIN_VOL="/share/ZFS530_DATA"   # QuTS hero ZFS storage pool
elif [ -d "/share/CACHEDEV1_DATA" ]; then
    MAIN_VOL="/share/CACHEDEV1_DATA"  # QTS ext4 storage pool
else
    # Generic lookup
    MAIN_VOL=$(/sbin/getcfg SHARE_DEF defVolMP -f /etc/config/def_share.info 2>/dev/null)
    MAIN_VOL="${MAIN_VOL%/}/_DATA"
fi

echo "Main storage pool path: ${MAIN_VOL}"
ls "${MAIN_VOL}/.qpkg/" 2>/dev/null | head -10
```

Core differences between QTS and QuTS hero:

| Item | QTS | QuTS hero |
|---|---|---|
| File system | ext4 | ZFS |
| Main storage pool path | `/share/CACHEDEV1_DATA/` | `/share/ZFS530_DATA/` |
| Snapshot method | LVM snapshot | ZFS native snapshot (more efficient) |
| Storage deduplication | Via HBS3 | ZFS native deduplication |
| Memory requirement | Lower | Higher (ZFS needs more memory) |
| QPKG install path | `CACHEDEV1_DATA/.qpkg/` | `ZFS530_DATA/.qpkg/` |

**Cross-check (GitHub qnap-docker project)**:
```sh
# That project dynamically detects all possible storage pool paths:
# /share/CACHEDEV1_DATA/docker  ← QTS
# /share/ZFS530_DATA/docker     ← QuTS hero
# /share/USB/backup             ← USB storage
```

---

## 8. Recommended Docker Directory Structure

Recommended structure:

```text
Recommended directory structure:
/share/docker/              ← create as a standalone shared folder (not a subdirectory)
├── appdata/                ← per-container configuration and data (subdirectories by container name)
│   ├── plex/
│   ├── jellyfin/
│   ├── portainer/
│   └── ...
├── compose/                ← Compose project files (can be managed with git)
│   ├── media-stack/
│   │   └── docker-compose.yml
│   └── ...
└── secrets/                ← sensitive information (do not put in git)
    ├── db_password.txt
    └── api_key.txt

/share/media/               ← media files (separate share, easier permission management)
/share/backup/              ← backup directory
```

**Why `docker/` should be a standalone shared folder rather than a subdirectory**:
- Permissions can be set independently (only the Docker user can access it)
- Convenient for independent HBS3 backup
- Avoids mixing with user data shared folders, which causes permission confusion

---

## 9. Preventing Port Conflicts (Production Practice Advice)

Port planning advice from GitHub projects such as QNAP-HomeLAB:

```text
Ports used by QTS by default:
- 8080 → QTS Web UI (HTTP)
- 443  → QTS Web UI (HTTPS)  ← conflicts with SSL termination/reverse proxy
- 80   → QTS Web Server      ← conflicts with reverse proxy
- 22   → SSH

If you want to run a reverse proxy such as Traefik/Nginx Proxy Manager, change the QTS ports:
- 8080 → change to 8480 (Control Panel → System → General Settings → System Port)
- 443  → change to 8443
- 80   → change to 8180 (Control Panel → Applications → Web Server)
- 22   → change to 22222 (Control Panel → Network & File Services → Telnet/SSH → SSH port)

How to reach QTS after the change:
https://NAS_IP:8443   ← HTTPS management interface
http://NAS_IP:8480    ← HTTP management interface
```

---

## 10. qpkg.conf File Becomes Empty (Rare but Devastating)

**Symptom**: `cat /etc/config/qpkg.conf` in SSH outputs nothing, no QPKG path can be resolved, and the `docker` command is not found.

**Causes**:
- In extreme cases `/etc/config/qpkg.conf` can become 0 bytes
- Usually caused by write operations being truncated when the RAM disk is extremely tight

**Diagnosis**:
```sh
ls -la /etc/config/qpkg.conf
# If the size shows 0, it is corrupted
wc -l /etc/config/qpkg.conf   # 0 = empty file
```

**Handling**:
- Reboot the NAS (QTS rebuilds qpkg.conf at startup)
- If it is still empty after the reboot, reinstall/repair the QPKGs through QTS GUI → App Center
- This is extremely rare and is usually triggered by a full RAM disk

---

## 11. /etc/hosts Is Not Persistent (Some Models)

```sh
# On some QNAP models, /etc/hosts is on the RAM disk
# After a reboot QNAP regenerates it from a template, and manually added entries disappear

# The correct way to persist hosts:
# Via QTS GUI → Control Panel → Network & Virtual Switch → Hostname → Edit
# Or append at startup through autorun.sh
```

---

## 12. QNAP's Special /opt Directory Structure

```sh
# The /opt directory is the aggregation point for QPKG app symlinks
# Each QPKG usually creates this at startup:
ln -sf $QPKG_ROOT /opt/$QPKG_NAME

# The /opt directory itself may be on the RAM disk or on /mnt/ext
# After a reboot the symlinks in /opt/ disappear and are recreated by the QPKG startup scripts
ls -la /opt/

# If Entware is installed:
ls /opt/bin/    # Entware toolchain
```

---

## 13. Quick Reference for Debugging and Diagnosis

Quick diagnosis when you hit "configuration lost after reboot", "file disappeared", or "command not found":

```sh
# 1. Confirm the file system mounts
df -h | head -20

# 2. Confirm whether the target path of the operation is on persistent storage
readlink -f /path/to/target   # resolve the real path of the symlink
# If the resolved result is not under /share/ or /etc/config/, it may be lost after a reboot

# 3. Confirm the integrity of qpkg.conf
wc -l /etc/config/qpkg.conf

# 4. Confirm the /mnt/ext space
df -h | grep ext

# 5. Confirm the ramdisk usage
df -h | grep ' /$'

# 6. View the startup logs
cat /var/log/qnap-agent-init.log 2>/dev/null | head -50
tail -50 /var/log/messages | grep -iE 'start|init|boot|mount'
```
