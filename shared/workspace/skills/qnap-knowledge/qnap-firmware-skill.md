---
name: qnap-firmware
description: QNAP QTS firmware version management, upgrade precautions, upgrade failure recovery, version rollback, and a summary of known issues.
---

# QNAP Firmware Management

> Scope: QTS 5.x firmware management
> Use cases: firmware upgrade, upgrade failure recovery, version confirmation, pre-upgrade assessment

---

## ⚠️ Firmware Upgrade Warning

```text
Confirm before upgrading:
1. A complete external backup exists (a failed upgrade can make the system unusable)
2. Check community feedback and confirm the target version has no major bugs (especially a newly released version)
3. Do not upgrade to an RC (release candidate) version (unstable)
4. Do not power off or reboot during the upgrade

Versions with known issues:
- QTS 5.2.2 Build 20241114 → cannot log in after upgrade (reported by many users)
  → Upgrade to a later fixed version, or roll back to QTS 5.2.1
```

---

## 1. Check the Current Version

```sh
# Check the system version
cat /etc/os-release
uname -a

# Check detailed version info via getcfg
/sbin/getcfg System Version -f /etc/config/uLinux.conf
/sbin/getcfg System Build -f /etc/config/uLinux.conf
/sbin/getcfg System Model -f /etc/config/uLinux.conf

# Combined display
echo "Model: $(/sbin/getcfg System Model -f /etc/config/uLinux.conf 2>/dev/null)"
echo "Version: $(/sbin/getcfg System Version -f /etc/config/uLinux.conf 2>/dev/null)"
echo "Build: $(/sbin/getcfg System Build -f /etc/config/uLinux.conf 2>/dev/null)"
```

---

## 2. List Installed QPKGs

```sh
# List all installed QPKGs
/sbin/getcfg -f /etc/config/qpkg.conf -a | grep '^\[' | tr -d '[]'

# Check the version of an app
# Query app status: /sbin/getcfg <AppName> Enable -f /etc/config/qpkg.conf

# Check whether an app is enabled
# List all QPKGs: /sbin/getcfg -f /etc/config/qpkg.conf -a | grep '^[' | tr -d '[]'
```

---

## 3. Firmware Upgrade Methods

### 3.1 Upgrade via the QTS Web Interface (Recommended)

```text
Control Panel → System → Firmware Update
→ Live Update → Check for Update
→ After confirming the version number, click Update
```

### 3.2 Upgrade via Qfinder

Use case: when the QTS interface is not accessible (e.g. corrupted firmware)

```text
Qfinder Pro → find the NAS → right-click → Firmware Update
→ Select the local .img firmware file
```

Firmware download: https://www.qnap.com/zh-tw/download

### 3.3 Check Upgrade Status via SSH

```sh
# View the firmware upgrade log
cat /var/log/qnap-agent-init.log 2>/dev/null | head -50
ls /tmp/qfwup* 2>/dev/null
```

---

## 4. QTS 5.2.2 Login Failure (Known Bug)

**Symptom:** After upgrading to QTS 5.2.2 Build 20241114 and doing a 3-second reset of the NAS, this error appears:
"Your login credentials are incorrect or account is no longer valid."

**Cause:** Security changes introduced by the firmware update broke the account authentication mechanism.

**Solutions:**

Method 1: Reset network and security settings via Qfinder
```text
Qfinder Pro → find the NAS → right-click → Reset to default network settings
```

Method 2: Roll back to QTS 5.2.1
```text
1. Download the QTS 5.2.1 firmware (from the QNAP website)
2. Via Qfinder → Firmware Update → select the .img file to force a downgrade
Note: downgrading may carry data compatibility risks; back up first
```

Method 3: Hard reset (last resort; clears the configuration)
```text
Hold the Reset button on the back of the NAS for 10 seconds (full reset)
Note: this clears all configuration, but usually does not delete shared folder data
```

---

## 5. QPKG App Update Management

```sh
# View apps pending updates
# List all QPKGs: /sbin/getcfg -f /etc/config/qpkg.conf -a | grep '^[' | tr -d '[]'

# Update via the GUI (recommended)
# Control Panel → App Center → Installed → Check for Updates
```

**Update principles:**
- Prioritize security patch updates (e.g. Malware Remover, SSL)
- Update important apps (HBS3, Container Station) during low-usage periods
- Do not update multiple critical apps at the same time

---

## 6. Pre-Upgrade Firmware Checklist

```sh
# 1. Confirm the current version
/sbin/getcfg System Version -f /etc/config/uLinux.conf
/sbin/getcfg System Build -f /etc/config/uLinux.conf

# 2. Check RAID status (make sure the array is healthy)
cat /proc/mdstat | head -20

# 3. Check disk space (the upgrade needs enough temporary space)
df -h

# 4. Check the system log for errors
tail -50 /var/log/messages | grep -iE 'error|fail|critical'

# 5. Check Docker container status
docker ps -a --format "table {{.Names}}\t{{.Status}}" 2>/dev/null

# 6. Confirm the backup is complete (check the last success time in HBS3)
```

Before upgrading you **must**:
- [ ] Have a complete external backup
- [ ] Check community feedback for the target version (wait at least 2 weeks)
- [ ] RAID status is normal (not degraded)
- [ ] Disk space is sufficient

---

## 7. Firmware Version History Highlights

| Version | Key changes | Notes |
|---|---|---|
| QTS 5.2.0 | Introduced Security Center | Final release fixed CVE-2024-6387 |
| QTS 5.2.1 | Stable release, security fixes | Recommended baseline version |
| QTS 5.2.2 Build 20241114 | **Known bug: cannot log in after upgrade on some models** | QNAP has quietly withdrawn this version for some models |
| QuTS hero h5.2.x | ZFS edition, stronger storage management | Higher hardware requirements; not suitable for low-spec NAS |

---

## 8. Safety Requirements

- Viewing version info: read-only, no confirmation needed
- Performing a firmware upgrade: must confirm; must not be interrupted during the upgrade
- Downgrading firmware: high risk, must confirm; GUI operation recommended
- Forced reset: highest risk, must confirm; clears the configuration
