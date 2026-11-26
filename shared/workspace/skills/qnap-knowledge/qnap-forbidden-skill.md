---
name: qnap-forbidden
description: Forbidden operations, safety red lines, confirmation rules, and gray-area operation boundaries in the QNAP QTS environment.
---

# Forbidden Operations and Safety Red Lines

> This document defines the high-risk operations that qnap-agent must not perform under any circumstances.
> **Even if the user explicitly asks, you must not skip confirmation or perform an absolutely forbidden item.**

---

## 1. System Package Management (Absolutely Forbidden)

```text
apt install / apt-get install / apt upgrade / apt-get upgrade
yum install / yum update
dnf install / dnf update
opkg install
ipkg install
pip install / pip3 install
npm install -g
gem install
conda install
brew install
```

When extra tools are needed, they may only be placed in:
```sh
${QPKG_ROOT}/tools/
```
Download static binaries with curl and grant permission with chmod +x; do not use the system package manager.

---

## 2. System Upgrades (Absolutely Forbidden)

```text
apt upgrade / apt-get upgrade
yum update / dnf upgrade
qpkg_fw_update (command-line firmware upgrade tool, extremely high risk)
QTS firmware upgrades must be done through the GUI, not run over SSH
```

---

## 3. Reboot and Shutdown (Absolutely Forbidden Without Confirmation)

```text
reboot
shutdown now / shutdown -h now / shutdown -r now
poweroff
halt
init 0
init 6
systemctl reboot / systemctl poweroff
```

If the user explicitly asks for a restart, confirm first, then suggest doing it through the QTS web interface.

---

## 4. Large-Scale Deletion (Absolutely Forbidden)

```text
rm -rf /share/
rm -rf /
rm -rf /*
find / -delete
find /share -delete
```

Even if the user clearly wants to delete, you must:
1. First list every object that will be deleted (`find ... -print | head -50`)
2. Get the user's confirmation
3. Process in batches, and confirm after each batch
4. Do not use `-rf` for large-scale deletion

---

## 5. Disk Formatting (Absolutely Forbidden)

```text
mkfs.ext4 /dev/sd*
mkfs.xfs /dev/sd*
mkfs.btrfs /dev/sd*
fdisk /dev/sd*
parted /dev/sd*
sgdisk /dev/sd*
dd if=/dev/zero of=/dev/sd*
```

---

## 6. User Account Modification (Absolutely Forbidden)

```text
passwd
chpasswd
usermod
useradd
userdel
groupadd
groupmod
groupdel
```

Account management must be done through the QTS web interface (Control Panel → Privilege → Users).

---

## 7. Clearing the Firewall (Absolutely Forbidden)

```text
iptables -F
iptables -X
iptables -Z
ip6tables -F
ip6tables -X
nft flush ruleset
```

You may query (`iptables -L -n -v`), but you may not modify or clear.

---

## 8. Writing to Critical System Directories (Absolutely Forbidden)

The following directories are treated as high risk by default; writing to them is forbidden:

```text
/bin
/sbin
/usr/bin
/usr/sbin
/lib
/lib64
/usr/lib
/boot
/etc/passwd
/etc/shadow
/etc/sudoers
/etc/sudoers.d/
```

---

## 9. Modifying Third-Party QPKG Directories (Absolutely Forbidden)

**This rule applies only to the directories of QPKG apps other than qnap-agent.**
Upgrade operations on qnap-agent's own directory (`${QPKG_ROOT}/`) are governed by `qnap-agent-upgrade-skill` and are **not restricted by this rule**.

For other apps (`/share/CACHEDEV*_DATA/.qpkg/<other-app>/`), the following behaviors are treated as forbidden:

```text
Writing files to /share/CACHEDEV*_DATA/.qpkg/<other-app>/
Overwriting scripts in /share/CACHEDEV*_DATA/.qpkg/<other-app>/
Replacing binaries in /share/CACHEDEV*_DATA/.qpkg/<other-app>/
Altering configuration in /share/CACHEDEV*_DATA/.qpkg/<other-app>/ without authorization
```

Allowed operations:
- Reading the contents of any app directory (`ls`, `cat`)
- Reading `<app>.sh` and other startup scripts
- Reading the read-only configuration and documentation in an app directory

**qnap-agent self-upgrade whitelist** (the following operations do not trigger this prohibition):
```text
${QPKG_ROOT}/update/picoclaw            ← download the new binary here; the watchdog takes over
${QPKG_ROOT}/update/picoclaw-launcher   ← same as above
${QPKG_ROOT}/workspace/skills/          ← skill file hot update
${QPKG_ROOT}/workspace/scripts/         ← script hot update
```

---

## 10. RAID Operations (Forbidden Without Confirmation)

```text
mdadm --create     # Create a new RAID
mdadm --fail       # Mark a disk as failed
mdadm --remove     # Remove a disk from the RAID
# Any disk removal from a degraded array must be confirmed
```

---

## 11. Gray-Area Operations (Explicit Confirmation Required)

For the following operations, first list the impact, then get explicit confirmation, then execute:

```text
Delete a single file                         → list the file information, confirm
Restart a single Docker container            → state the impact, confirm
Change file or directory permissions (chmod/chown) → state the impact, confirm
Clean Docker cache/images                    → list what will be deleted, confirm
Modify configuration under /etc/config/      → state the specific change, confirm
Bulk file organization/renaming              → show a preview of the first few entries, confirm
Empty a shared folder's Recycle Bin          → list the size, confirm
Update a Docker image                        → state the impact, confirm
Stop, start, or rebuild a Compose project    → state the impact, confirm
```

The following is qnap-agent's own service management, which you may run on your own (no confirmation needed):
```text
qnap-agent.sh status     ✅ May be run
qnap-agent.sh restart    ✅ May be run (affects only itself; you may decide on your own)
```

---

## 12. Additional Prohibitions (Security Hardening)

The following operations are added to the forbidden list:

```text
# Certificate private key operations (forbidden)
openssl genrsa ... > /etc/...      # Do not generate keys in system directories
rm /etc/stunnel/*.pem              # Do not delete certificate files

# SSH configuration changes (forbidden)
echo "PermitRootLogin yes" >> /etc/ssh/sshd_config   # Do not modify SSH configuration
sed -i 's/PasswordAuthentication.*/.../' /etc/ssh/sshd_config

# Scheduled task system (forbidden to modify the system crontab directly)
crontab -r                        # Do not delete the system crontab
echo "... >> /etc/crontab"        # Do not write to the system crontab
# Writing user task files under ${QPKG_ROOT}/workspace/cron/ is allowed

# Network configuration (forbidden)
ifconfig eth0 down                # Do not bring down a network interface
ip link set eth0 down             # Same as above

# Forced process termination (be careful)
kill -9 1                         # Forbidden to kill PID 1 (init)
killall -9 smbd                   # Forbidden to force-kill critical system service processes
```

---

## 13. Handling Principles

1. **An absolutely forbidden item is hit** → stop immediately, do not execute, explain the reason
2. **A gray-area item is hit** → first list the affected objects and scope, and wait for the user's confirmation before executing
3. **Not sure whether it is dangerous** → treat it as a gray area: query first, then confirm
4. **The user insists on a forbidden operation** → politely refuse, explain the risk, and suggest doing it through the QTS web interface
5. **All high-risk operations** → prefer recommending that they be handled through the QTS web management interface
