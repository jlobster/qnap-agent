---
name: qnap-performance
description: QNAP NAS performance optimization (faster SMB transfers, Windows 11 24H2 compatibility fixes, iSCSI tuning, Qtier caching, link aggregation, Docker performance management).
---

# QNAP Performance Optimization

> Scope: QTS 5.x performance tuning
> Use cases: slow transfer speeds, high CPU, SMB performance, slow Docker response

---

## 1. Performance Baseline Diagnostics

```sh
# CPU and memory
uptime
free -m
cat /proc/cpuinfo | grep -E 'model name|processor' | sort -u

# Disk I/O
iostat -x 1 5 2>/dev/null

# Network interfaces
ip -s link show

# Overall performance snapshot
vmstat 1 5

# Docker resources
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}\t{{.BlockIO}}"
```

---

## 2. Troubleshooting SMB Transfer Speed (the most common performance problem)

### 2.1 Diagnose the current SMB state

```sh
smbd --version 2>/dev/null || /usr/sbin/smbd --version 2>/dev/null
cat /etc/config/smb.conf | grep -E 'max protocol|min protocol|server signing|socket options'
smbstatus 2>/dev/null | head -30
```

### 2.2 Windows 11 24H2 causes a sharp speed drop (frequent problem)

**Symptom:** speed drops from 75-100 MB/s to 10-15 MB/s, or connections fail entirely.

**Root cause:** Windows 11 24H2 (Build 26100+) enforces SMB signing by default.

**One-step diagnosis (run on the Windows side):**
```powershell
winver                                                # confirm whether the version is 24H2
Get-SmbClientConfiguration | Select RequireSecuritySignature
# If it returns True → this is the problem
```

**Fix A (recommended, enable signing support on the NAS side):**
```text
QTS GUI → Control Panel → Network & File Services → Windows Sharing → Advanced Settings
→ SMB signing → choose "Auto" (sign if the client requires it)
```

**Fix B (disable required signing on the Windows side, acceptable on an internal network):**
```powershell
# Run in an administrator PowerShell (no reboot needed, takes effect immediately)
Set-SmbClientConfiguration -RequireSecuritySignature $false

# Or via the registry
reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters" /v RequireSecuritySignature /t REG_DWORD /d 0 /f
reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" /v RequireSecuritySignature /t REG_DWORD /d 0 /f
```

**Long-term solution (the most thorough):** create a separate account for each user and remove guest access entirely. This solves both the speed and the security problem and is fully compatible with the new security policy in Windows 11 24H2.

**Slow upload speed (writes):** in a 10GbE environment, some users found that after disabling SMB signing reads returned to normal but writes were still slow (10-15 MB/s). In that case also check:
- Switch configuration (whether jumbo frames are consistent)
- The QNAP-side SMB signing setting (the NAS side also needs "sign if the client requires it")
- Whether disk I/O has become the bottleneck (`iostat -x 1 5`)

### 2.3 Other SMB speed problems

**Problem: SMB protocol version fallback**
```sh
# Confirm the protocol version in use
smbstatus 2>/dev/null | grep -i 'SMB\|protocol'
```
Make sure SMB3.1.1 is enabled on the QNAP side (Control Panel → Windows Sharing → highest protocol version SMB3.1.1).

**Problem: Jumbo Frame mismatch**
```sh
# View the current MTU
ip link show | grep mtu
```
The MTU on the NAS, the switch, and the PC must **all** be set to 9000; if any one of them does not support it, keep all at 1500, otherwise performance gets worse.

**Problem: slow transfer of many small files**
SMB has per-file metadata request overhead, so for small files (<100KB) the protocol itself is the bottleneck. Alternatives:
- Use rsync instead of SMB for transfers (more efficient)
- Pack the files into an archive before transferring
- Consider switching to NFS (NFS beats SMB for small files)

**Problem: Office files report Access Denied on save**
Office needs to create temporary files when saving, and misconfigured Oplocks (file locking) cause conflicts.
```text
Control Panel → Network & File Services → Advanced Options → turn off "Enable opportunistic locking" (Oplocks)
```

---

## 3. SMB vs iSCSI Performance Comparison

Based on real test data (QNAP TS-462A + 2.5GbE environment):

| Scenario | SMB | iSCSI | Recommendation |
|---|---|---|---|
| Large files (>1GB sequential read/write) | ~295 MB/s | ~265 MB/s | Use SMB |
| Small files (1MB x 32768) | ~98-119 MB/s | ~167-293 MB/s | Use iSCSI |
| Multi-user concurrent access | Good | Poor | Use SMB |
| Database/virtual machines (single host) | Poor | Good | Use iSCSI |

---

## 4. iSCSI Performance Optimization

```sh
/etc/init.d/iscsi-target status 2>/dev/null
ss -tlnp | grep 3260
tgtadm --lld iscsi --op show --mode target 2>/dev/null
```

**Tuning recommendations:**
- Use **thick provisioning** (Thick Provisioning) rather than thin provisioning for better sequential read/write performance
- Use one LUN per CPU thread (4-core CPU → 4+ LUNs recommended)
- Give each high-load application its own LUN to avoid I/O contention
- Enable iSER when you have an RDMA NIC (latency drops from 0.9ms to 0.5ms)

---

## 5. Qtier Auto Tiering

**Use case:** the NAS has both HDDs and SSDs installed, and the SSDs cache hot data.

```sh
/usr/sbin/lvm lvs 2>/dev/null | grep -i tier
cat /proc/fs/qtier_info 2>/dev/null
lsblk | grep -v loop
```

**Notes:**
- Use at least 2 SSDs and put them in RAID 1 (single-disk failure risk)
- Configuring the read cache and write cache separately works better
- Storage & Snapshots → Storage Pool → Qtier settings

---

## 6. Link Aggregation

```sh
ip link show
ethtool eth0 2>/dev/null | grep -E 'Speed|Duplex|Link'
cat /proc/net/bonding/bond0 2>/dev/null
```

| Mode | Description | Use case |
|---|---|---|
| Active-Backup | One active, one standby | High availability, no added bandwidth |
| Balance-Round-Robin | Sends in turn | Multi-client scenarios |
| 802.3ad LACP | Needs switch support, maximizes bandwidth | Enterprise environments |
| Adaptive Load Balancing (ALB) | Receive-side load balancing | No special switch configuration needed |

---

## 7. Docker Performance

```sh
# View resource usage
docker stats --no-stream

# Space analysis
docker system df
docker system df -v
```

**Cleanup recommendations (ordered by danger):**

```sh
docker image prune          # dangling images (safe, no confirmation needed)
docker container prune      # stopped containers (run after confirming)
docker volume prune         # unused volumes (⚠️ dangerous, always confirm the data!)
docker system prune         # full cleanup (⚠️ run after confirming)
```

**Container logs filling the disk:**
```sh
# Find the container with the largest log
docker inspect <container-name> | grep LogPath
du -sh $(docker inspect --format='{{.LogPath}}' <container-name> 2>/dev/null)

# Limit log size (configure in docker-compose.yml)
services:
  myapp:
    logging:
      driver: "json-file"
      options:
        max-size: "100m"
        max-file: "3"
```

---

## 8. System-Level Performance Monitoring

```sh
# Live CPU monitoring
top -b -n 3 | head -30

# I/O wait problems
grep -i 'io wait\|iowait\|ata.*error\|blk_update_request' /var/log/messages | tail -20
dmesg | grep -iE 'I/O error|ata.*error' | tail -10

# Out of memory (OOM)
grep -i 'OOM\|out of memory\|killed process' /var/log/messages | tail -10
dmesg | grep -i 'OOM\|out of memory' | tail -5
```

---

## 9. Common Performance Problems Quick Reference

| Symptom | First check | Direction of fix |
|---|---|---|
| SMB speed drops sharply after a Win11 upgrade | `winver` to confirm whether it is 24H2 | Enable SMB signing support on the NAS side, or disable required signing on the Windows side |
| SMB speed < 50 MB/s (gigabit) | SMB version, SMB signing | Confirm SMB3.1.1, check the Signing setting |
| SMB speed < 100 MB/s (10GbE) | Jumbo Frame, CPU | 9K MTU across the whole path, check the switch configuration |
| Docker containers respond slowly | `docker stats` | Analyze resource usage, set CPU/memory limits |
| CPU constantly > 80% | Background tasks | Check media scanning, antivirus, RAID rebuild |
| Disk I/O constantly 100% | `iostat` + `/proc/mdstat` | RAID rebuild, snapshot operations, Qtier migration |
| NAS slow overall | Memory usage | Check memory with `free -m`, restart memory-heavy containers |

---

## 10. Safety Requirements

- Performance queries (iostat, top, docker stats): read-only, no confirmation needed
- Changing network configuration (MTU, link aggregation): must confirm, a wrong configuration can cut off the network
- Changing Docker container resource limits: inform the user
- `docker volume prune`: must confirm, accidental deletion cannot be undone
