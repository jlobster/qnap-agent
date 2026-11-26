---
name: qnap-raid
description: QNAP QTS RAID array status queries, degraded-array recovery, disk replacement, manual rebuild, and common troubleshooting flows. Includes plenty of real-world experience from forum users.
---

# QNAP RAID Management and Failure Recovery

> Scope: QTS 5.x / 4.5.x RAID management
> Use cases: RAID degraded warnings, failed-disk replacement, failed rebuilds, read-only mode recovery

---

## ⚠️ The Most Important RAID Principles

```text
RAID is not a backup! RAID only provides redundancy and cannot replace an off-site backup.
Never pull disks at random while the array is degraded.
Before replacing a disk, confirm that it is the failed disk that has left the array, not a member disk that is still in the array.
```

---

## 1. Querying RAID Status

### 1.1 Basic status

```sh
# View RAID details (core command)
cat /proc/mdstat

# View details of all md devices
for md in /dev/md*; do
    echo "=== ${md} ==="
    mdadm --detail "${md}" 2>/dev/null
done

# View storage pool status (via the log)
tail -100 /var/log/messages | grep -iE 'raid|degraded|failed|rebuild|mdadm'

# List disks
lsblk
cat /proc/partitions
```

### 1.2 SMART health check

```sh
# View SMART information for a single disk
smartctl -a /dev/sda
smartctl -H /dev/sda   # health summary only

# Check the health of all disks in bulk
for disk in /dev/sd[a-z]; do
    [ -b "${disk}" ] || continue
    health=$(smartctl -H "${disk}" 2>/dev/null | grep 'overall-health' | awk '{print $NF}')
    echo "${disk}: ${health}"
done
```

**Note:** smartctl may not be installed with QTS; it may be at `/usr/local/sbin/smartctl` or need to be called from a tools directory.

---

## 2. RAID Level Reference

| RAID level | Minimum disks | Failed disks tolerated | Characteristics |
|---|---|---|---|
| RAID 0 | 2 | 0 | No redundancy, highest performance, one bad disk destroys everything |
| RAID 1 | 2 | 1 (with 2 disks) | Mirror, safe but only 50% space utilization |
| RAID 5 | 3 | 1 | Striping + parity, balance of performance and safety |
| RAID 6 | 4 | 2 | Dual parity, tolerates 2 simultaneous failures |
| RAID 10 | 4 | At most 1 per pair | Mirror + striping, good performance and safety |

**Important RAID 5 notes (frequent forum mistakes):**
- A degraded RAID 5 (1 bad disk) can still be read and written, but has **no redundancy**
- If one more disk fails at that point → **all data is lost and cannot be recovered**
- Replace the disk and rebuild immediately after it degrades; do not delay

---

## 3. RAID Degraded Recovery Flow

### 3.1 Normal case (GUI)

1. Identify the failed disk number (check the QTS Control Panel alerts)
2. Hot-swap in a disk of equal or larger capacity (replace the disk while the NAS is running)
3. Log in to QTS → Storage & Snapshots → select the degraded array → Manage → Rebuild RAID Array
4. Select the new disk → Apply
5. Wait for the rebuild to finish (a few hours to dozens of hours depending on data volume)

### 3.2 Rebuild did not start automatically (common forum problem)

Symptom: after replacing the disk the RAID still shows Degraded, and the new disk's status shows "not member" or "spare"

**Solution (verified by users):**
```text
QTS Web UI → Storage & Snapshots → select the storage pool
→ Manage the degraded RAID group → Manage → Configure spare disk
→ Select the newly inserted disk → Apply
The rebuild starts immediately
```

If the UI route does not work, add it manually via SSH:

```sh
# Find the md device name
cat /proc/mdstat

# Confirm the new disk's partitions (replace sdb with the actual disk)
fdisk -l /dev/sdb

# Manually add the new disk's partition to the RAID (replace md1 and sdb3 with the actual values)
mdadm /dev/md1 --add /dev/sdb3

# Confirm the rebuild has started
mdadm --detail /dev/md1 | grep -E 'State|Rebuild'
cat /proc/mdstat
```

**Note:** the partition number is usually 3 (e.g. `/dev/sdb3`) because QNAP uses a fixed partition layout. Confirm with `fdisk -l /dev/sdb`.

### 3.3 Read-Only mode recovery

**Cause:** a RAID 5/6 that is already degraded has a member disk develop bad blocks, and the system switches to read-only to protect the data.

**Correct order of handling:**
```text
1. [Do not pull any disk!] First confirm which one is the "failed disk" that has left the array and which is the "bad-block disk" still in the array
2. Replace the "failed disk" that has left the array → rebuild the array
3. When the rebuild finishes, the array has redundancy again
4. Then replace the member disk with bad blocks → rebuild again
5. Never reverse this order!
```

**Copying data out (still readable in read-only mode):**
```sh
# Take advantage of read-only mode to copy data elsewhere
rsync -avh --progress /share/SourceShare/ /share/BackupLocation/
```

---

## 4. Attempting Data Recovery After a RAID 5 Double-Disk Failure

**Conclusion:** if two disks of a RAID 5 fail at the same time, both the vendor and the community confirm: **standard methods cannot recover the data**.

```text
RAID 5 can tolerate only 1 failed disk.
2 simultaneous failures = data cannot be recovered with software.
```

**If you have a backup:** rebuild the array and restore from the backup.

**If you have no backup and want to maximize data recovery:**
1. Do not write any data to the NAS
2. Contact a professional data recovery company (such as DriveSavers or Ontrack)
3. Do not try `mdadm --create` yourself to overwrite; it destroys the remaining data

**Check SMART over SSH to judge disk state:**
```sh
smartctl -a /dev/sda3
smartctl -a /dev/sdb3
smartctl -a /dev/sdc3
```

---

## 5. Disk Replacement Best Practices

### 5.1 Pre-replacement checklist
```sh
# 1. Confirm the current RAID state
cat /proc/mdstat

# 2. Confirm the number of the disk to replace (confirm from the NAS panel LED or the QTS UI, do not guess from the command line)
lsblk

# 3. Confirm the new disk's capacity is >= the old disk
# QNAP requirement: the new disk's capacity must be >= the smallest member disk's capacity

# 4. Confirm the new disk is on the compatibility list (checking is recommended)
# https://www.qnap.com/en/compatibility/
```

### 5.2 Hot-swap notes
- Most QNAP models support hot-swapping, but check the model specifications first
- When hot-swapping, first "remove" the disk in the QTS UI, then physically pull it out
- After inserting the new disk, wait for the system to detect it (usually within 30 seconds) before acting in the UI
- **Do not replace multiple disks at the same time** (replacing 2 disks at once in a RAID 5 = all data lost)

### 5.3 Notes during a rebuild
```sh
# Monitor rebuild progress
watch -n 60 cat /proc/mdstat

# Disk I/O during the rebuild
iostat -x 5

# Do not do the following during a rebuild:
# - Large file transfers (they significantly lengthen the rebuild)
# - Disk checks
# - Firmware upgrades
```

---

## 6. Interpreting Common RAID Error Messages

| Error message | Meaning | Action |
|---|---|---|
| `RAID device in degraded mode` | 1 disk has left the array | Identify the failed disk, replace it, and rebuild |
| `Disk 2 removed` | Disk 2 was removed by the system | Check SMART to confirm whether it is really bad |
| `HDD SMART Rapid Test: Failed` | The disk's SMART rapid test failed | Arrange to replace the disk |
| `NCQ timeout error` | SSD or HDD NCQ command timed out | The disk may be failing; check SMART |
| `Host: SSD 1 Disabled NCQ since timeout error` | NCQ disabled because of a timeout | Same as above; check that disk first |
| `RAID Recovery failed` | The recovery operation failed | Multiple disks failed at once; professional data recovery needed |

---

## 7. Routine Maintenance Recommendations

```sh
# View bad-block scan results
tail -50 /var/log/messages | grep -i 'badblock\|bad_block\|sector'

# Check the reallocated sector count (Reallocated Sectors) of all disks
for disk in /dev/sd[a-z]; do
    [ -b "${disk}" ] || continue
    reallocated=$(smartctl -A "${disk}" 2>/dev/null | awk '/^  5/{print $10}')
    echo "${disk} reallocated sectors: ${reallocated}"
done
```

**Recommended QTS scheduled tasks:**
- Run a SMART test every month (Control Panel → Storage & Snapshots → Disk Health)
- Run a bad-block scan every quarter
- Check every year whether any disk has exceeded 5 years of service life

---

## 8. Safety Requirements

- RAID status queries are read-only and need no confirmation
- Any `mdadm` write operation (--add/--remove/--fail/--create) must be confirmed
- Before hot-pulling a disk, confirm it is the failed disk that has left the array
- Do not pull disks at random from a degraded array
- If the rebuild has not started, try the GUI first, then consider manual SSH operations
