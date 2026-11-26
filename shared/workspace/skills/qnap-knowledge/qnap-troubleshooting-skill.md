---
name: qnap-troubleshooting
description: Diagnosis and solutions for common QNAP NAS failures. Covers boot failures, storage failures, network connectivity failures, QPKG app failures, Docker failures, and system performance failures, with real-world case handling flows.
---

# QNAP Troubleshooting Guide

> Scope: troubleshooting all kinds of failures on QTS 5.x / 4.5.x
> Use cases: NAS abnormalities, service outages, storage alarms, network unreachable

---

## 1. Boot Failures

### 1.1 NAS has no power at all

**Troubleshooting steps:**

```text
1. Confirm the power cable is plugged in firmly at both ends
2. Try a different outlet
3. Check the adapter's specifications and appearance (bulging/burnt)
4. Remove all hard drives, leave only the power cable, and try to power on
5. Unplug the power cable, hold the power button for 30 seconds to discharge static, then plug in and try again
```

**LPC clock aging problem (TS-x51/x53 models):**
- Symptom: the fan spins briefly at power-on then stops, one beep, then no response
- Cause: the LPC clock chip ages, appearing after about 5-8 years of use
- Fix: send it in for repair to replace the LPC clock chip

### 1.2 Stuck at the QNAP logo screen

```text
Case A: hard drive problem → remove all hard drives and try to boot (if it boots → one of the drives has a problem)
Case B: corrupted firmware → Qfinder Pro → firmware update → force update
Case C: memory compatibility → remove any non-original memory modules
Case D: RAID corruption → contact QNAP support
```

### 1.3 Login page reports "incorrect credentials"

Common after upgrading to QTS 5.2.2:

```text
Fix A: Qfinder Pro → find the NAS → reset network and security settings
Fix B: roll back to QTS 5.2.1 (download the firmware from the QNAP website → force-flash with Qfinder)
Fix C (last resort): hold the Reset button on the back of the NAS for 10 seconds (clears configuration, does not delete data)
```

---

## 2. Storage Failures

### 2.1 RAID degraded warning

```sh
# View the current RAID state
cat /proc/mdstat

# View details
for md in /dev/md*; do
    echo "=== ${md} ==="
    mdadm --detail "${md}" 2>/dev/null | grep -E 'State|Active|Failed|Rebuild'
done
```

**Handling principles:**
1. Do not pull disks at random while degraded
2. First confirm which disk is the failed one (State: faulty in `mdadm --detail`)
3. After replacing the failed disk, the RAID rebuilds automatically
4. During the rebuild NAS performance drops; avoid heavy reads and writes

### 2.2 Storage pool read-only mode

```sh
# Confirm the read-only state
df -h
mount | grep -E 'ro[,\)]'

# Clear read-only (after deleting snapshots)
/etc/init.d/init_lvm.sh

# File system check (GUI)
# Storage & Snapshots → right-click the volume → Manage → Action → Check File System
```

> For the detailed flow see: `qnap-snapshot-recovery-skill.md`

### 2.3 Abnormal disk indicator lights

| Light state | Possible cause | Action |
|---|---|---|
| Solid orange | RAID degraded | Replace the failed disk immediately |
| Fast red blinking | Disk I/O error | Check SMART, prepare to replace the disk |
| Continuous rapid blinking | RAID rebuilding | Wait for the rebuild to finish |
| Light off but disk present | Disk not detected | Reseat it, check the connector |

---

## 3. Network Connectivity Failures

### 3.1 Cannot access via SMB

```sh
# 1. Service status
/etc/init.d/smbd status 2>/dev/null
ss -tlnp | grep ':445'

# 2. Configuration check
testparm 2>/dev/null | head -20

# 3. Firewall check
iptables -L INPUT -n | grep -E '445|139'
```

**Windows 11 24H2 users:**
- The SMB signing policy may be slowing things down (see qnap-network-skill.md)

### 3.2 Docker container cannot reach the internet

```sh
# Check the Docker network
docker network inspect bridge | grep -E 'Subnet|Gateway'

# Check the container DNS
docker exec <container-name> cat /etc/resolv.conf
docker exec <container-name> ping -c 3 8.8.8.8
```

Fix: specify DNS servers in Compose (`dns: [8.8.8.8, 1.1.1.1]`)

### 3.3 SSH connection refused

```sh
# Check the SSH service
ss -tlnp | grep ':22'
cat /etc/ssh/sshd_config | grep -E 'Port|PermitRoot|MaxAuth'

# Check IP access protection (whether the IP has been blocked)
# Control Panel → Security → IP Access Protection → view the block list
```

---

## 4. QPKG App Failures

### 4.1 App will not start

```sh
# General troubleshooting flow
QPKG_NAME="<app-name>"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf 2>/dev/null)

# 1. Confirm it is installed
[ -z "${QPKG_ROOT}" ] && echo "Not installed" || echo "Path: ${QPKG_ROOT}"

# 2. Confirm the enabled state
/sbin/getcfg ${QPKG_NAME} Enable -f /etc/config/qpkg.conf

# 3. View the startup script
ls "${QPKG_ROOT}"/*.sh 2>/dev/null
cat "${QPKG_ROOT}/${QPKG_NAME}.sh" 2>/dev/null | head -30

# 4. View the logs
ls "${QPKG_ROOT}"/log/ 2>/dev/null
ls "${QPKG_ROOT}"/logs/ 2>/dev/null
tail -50 "${QPKG_ROOT}"/log/*.log 2>/dev/null | head -80

# 5. System log
grep -i "${QPKG_NAME}" /var/log/messages | tail -20
```

### 4.2 Container Station failures

```sh
QPKG_NAME="container-station"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)

# PATH problem (after the CS3 upgrade)
export PATH=$PATH:${QPKG_ROOT}/bin:${QPKG_ROOT}/usr/local/lib/docker/cli-plugins

# Verify docker compose is available
docker compose version

# CS3 project path
ls /share/Container/container-station-data/application/
```

---

## 5. Performance Failures

### 5.1 NAS slow overall

```sh
# CPU load
uptime
top -b -n 1 | head -20

# Memory
free -m

# Disk I/O
iostat -x 1 5 2>/dev/null

# Find high-resource processes
ps aux --sort=-%cpu | head -15
ps aux --sort=-%mem | head -15

# Docker resources
docker stats --no-stream
```

**Common causes:**
- Media scanning (Photo Station/Music Station background scans)
- RAID rebuild
- Snapshot operations
- Docker container memory leaks

### 5.2 Disk I/O constantly at 100%

```sh
# View I/O per disk
iostat -x 5 3

# View which processes are accessing the disk
lsof /share/CACHEDEV1_DATA/ 2>/dev/null | awk '{print $1}' | sort | uniq -c | sort -rn | head -10

# Check whether a RAID rebuild is running
cat /proc/mdstat | grep -E 'rebuild|recovery|resync'
```

### 5.3 OOM (out of memory)

```sh
# View OOM events
grep -i 'OOM\|out of memory\|killed process' /var/log/messages | tail -10
dmesg | grep -i 'OOM\|out of memory' | tail -5
```

Fix: limit container memory through Docker `deploy.resources.limits.memory`, or stop unnecessary services.

---

## 6. Known Bug Quick Reference

| Version | Problem | Fix |
|---|---|---|
| QTS 5.2.2 Build 20241114 | Cannot log in after upgrade | Roll back to 5.2.1 or reset network settings with Qfinder |
| After the CS3 upgrade | docker compose not found over SSH | Update PATH or use the full path |
| Windows 11 24H2 | SMB speed drops sharply | Enable SMB signing support on the NAS side |
| Any version | crontab is lost after reboot | Write to /etc/config/crontab instead of the system crontab |

---

## 7. Log Location Quick Reference

```sh
# Main system log
tail -100 /var/log/messages
dmesg | tail -30

# qnap-agent logs
QPKG_ROOT=$(/sbin/getcfg qnap-agent Install_Path -f /etc/config/qpkg.conf)
tail -50 ${QPKG_ROOT}/log/watchdog.log
tail -50 ${QPKG_ROOT}/log/qnap-agent.log

# Docker logs
docker logs --tail 100 <container-name>

# Specific app logs (via the QPKG path)
QPKG_NAME="<app-name>"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)
ls "${QPKG_ROOT}"/log/ 2>/dev/null
tail -50 "${QPKG_ROOT}"/log/*.log 2>/dev/null | head -80
```
