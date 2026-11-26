---
name: qnap-knowledge
description: "Complete QNAP system knowledge base v3, covering the full skill set of storage, RAID, Docker, networking, security, backup, media automation, performance tuning, and pitfall avoidance. Applicable to the Agent handling all kinds of problems in the QNAP QTS environment."
metadata: {"nanobot":{"emoji":"🔧","requires":{},"install":[]}}
---

# QNAP System Knowledge Base (Full Edition v3)

> **⚠️ Core principle: QTS ≠ Ubuntu/Debian/CentOS**
> - Standard Linux operations may damage the system or cause data loss
> - When handling QNAP problems you **must first read** this file and the corresponding sub-skill
> - All dangerous operations must be confirmed before execution

---

## Sub-skill Index

| Problem type | File to read |
|---|---|
| System commands, paths, service management, QPKG structure, command-line installation, Apache | `qnap-system-skill.md` |
| **RAM disk pitfalls, crontab persistence, settings lost on reboot, CS3 paths** | `qnap-quirks-skill.md` ← **must read** |
| Storage queries, file operations, disk space, shared folders | `qnap-storage-skill.md` |
| RAID failures, degraded-state recovery, disk replacement | `qnap-raid-skill.md` |
| Snapshot recovery, thick volume space limits, read-only storage pool repair | `qnap-snapshot-recovery-skill.md` |
| Network configuration, ports, Windows 11 24H2 SMB, Tailscale | `qnap-network-skill.md` |
| Docker, Compose, Container Station 3, PUID/PGID, image mirrors | `qnap-docker-skill.md` |
| Media files, ffmpeg, the Arr suite, Plex/Emby/Jellyfin | `qnap-media-skill.md` |
| QuMagie, Photo Station migration, Video Station, QVR, common Docker images | `qnap-application-skill.md` |
| Backup, HBS3, snapshot strategy, the 3-2-1 rule | `qnap-backup-skill.md` |
| Security hardening, Deadbolt ransomware, VPN options | `qnap-security-skill.md` |
| Performance tuning, SMB acceleration, iSCSI, Qtier | `qnap-performance-skill.md` |
| Firmware upgrades, recovery from failed upgrades, known buggy versions | `qnap-firmware-skill.md` |
| ZeroTier, OpenList, NPS, GoCron, sherpa | `qnap-plugins-skill.md` |
| Entware package manager (3500+ tools, opkg) | `qnap-entware.md` |
| Shared folders, SMB/NFS/FTP/WebDAV | `qnap-shares-skill.md` |
| Comprehensive troubleshooting (boot/storage/network/applications/performance) | `qnap-troubleshooting-skill.md` |
| SSL certificates, Let's Encrypt, stunnel, acme.sh, certificate renewal | `qnap-ssl-skill.md` |
| Prohibited operations and safety red lines | `qnap-forbidden-skill.md` |
| Command quick reference | `qnap-cli-reference-skill.md` |
| Agent upgrade or rollback | `qnap-agent-upgrade-skill.md` |
| Organizing new skill packages | `qnap-learning-skill.md` |

---

## 🚫 Absolutely Prohibited Operations

```text
❌ apt/yum/dnf/pip/npm install          system package management (except opkg inside /opt if Entware is installed)
❌ reboot / shutdown / poweroff          reboot/shutdown (without confirmation)
❌ rm -rf /share/ or rm -rf /           large-scale deletion
❌ mkfs / fdisk / parted / dd of=/dev/  disk formatting
❌ passwd / usermod / useradd            user management
❌ iptables -F / nft flush               flushing the firewall
❌ writing to /bin /sbin /usr /etc/passwd      system directories
❌ mdadm --create/--fail/--remove       RAID operations (without confirmation)
❌ writing to .qpkg/<non-agent app>/             third-party QPKG directories
❌ crontab -e (direct editing)               use /etc/config/crontab instead
```

---

## ✅ Confirmation Required Before Operating

- Deleting any file / bulk operations / changing permissions
- Restarting any Docker container or application service
- Writing anything to /etc/config/
- Any operation involving RAID member disks
- Firmware or QPKG updates

---

## ⚡ Key Points to Remember (frequent pitfalls)

```text
1. The / root directory is a RAM disk, and its contents are cleared on reboot
   → put configuration in /etc/config/ or /share/, and data in /share/
   → /root/.bashrc disappears on reboot! Write to /etc/config/profile

2. Command to query a QPKG
   → use /sbin/getcfg <App> Install_Path -f /etc/config/qpkg.conf

3. crontab -e is lost on reboot
   → write to /etc/config/crontab, then run crontab /etc/config/crontab

4. The Compose command on CS3 is docker compose (with a space), not docker-compose

5. After Windows 11 24H2, SMB signing is forced on → speed drops sharply or connections fail
   → enable "sign if the client requires it" on the QTS side

6. A snapshot is not a backup, and is not extra storage space
   → when restoring a thick volume snapshot, the target must have enough space; see qnap-snapshot-recovery-skill.md

7. The QuTS hero path is /share/ZFS530_DATA/, not CACHEDEV1_DATA/

8. Never casually pull a disk while RAID is in a degraded state
```

---

## Path Baseline

```sh
QPKG_NAME="qnap-agent"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf 2>/dev/null)

${QPKG_ROOT}/workspace/skills/    # skills directory
${QPKG_ROOT}/tools/              # extra tools (static binaries)
/share/CACHEDEV1_DATA/           # main storage pool (QTS)
/share/ZFS530_DATA/              # main storage pool (QuTS hero)
/etc/config/                     # persistent configuration directory
/etc/config/qpkg.conf            # QPKG installation information
/etc/config/crontab              # persistent crontab
/var/log/messages                # main system log
```

---

## Quick Classification of Common Symptoms

| Symptom | Read first |
|---|---|
| Files/configuration disappear after reboot | **qnap-quirks-skill.md** |
| SMB speed drops sharply/disconnects after the Win11 upgrade | qnap-network-skill.md (24H2 section) |
| Snapshot restore fails/storage pool is read-only | qnap-snapshot-recovery-skill.md |
| RAID degraded warning | qnap-raid-skill.md |
| Files encrypted as .deadbolt | qnap-security-skill.md |
| Docker container cannot start | qnap-docker-skill.md |
| NAS is slow overall/high CPU | qnap-troubleshooting-skill.md |
| Cannot log in after a firmware upgrade | qnap-firmware-skill.md |
| ZeroTier/Tailscale configuration | qnap-plugins-skill.md / qnap-network-skill.md |
| HTTPS certificate expired/request failed/renewal | qnap-ssl-skill.md |
| Media library automation (the Arr suite) | qnap-media-skill.md |
| Photo Station discontinued, migration | qnap-application-skill.md |
| Need to install system tools (jq/python3, etc.) | qnap-entware.md |

---

## SSL Certificate Key Points

```text
/etc/stunnel/stunnel.pem  = the core HTTPS certificate file (format: private key + certificate + intermediate chain concatenated)
→ this file persists across reboots (linked to /mnt/HDA_ROOT/.config/stunnel/)

Certificate deployment: cat privkey.pem fullchain.pem > /etc/stunnel/stunnel.pem
Restart services: /etc/init.d/stunnel.sh stop && start; /etc/init.d/Qthttpd.sh stop && start

Certificate request tool priority: QTS GUI > acme.sh(DNS-01) > qnap-letsencrypt(HTTP-01)
Tools and certificate scripts must be placed under /share/ (outside the RAM disk), not in /root/ or /etc/ssl/
```
