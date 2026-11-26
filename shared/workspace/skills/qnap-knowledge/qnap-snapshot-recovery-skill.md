---
name: qnap-snapshot-recovery
description: Practical guide to QNAP QTS snapshot recovery. Covers the space limits of thick-volume snapshot restores, the repair flow for read-only storage pools, cross-pool data migration and recovery, and the recommendation to convert thick volumes to thin volumes. Must-read when a storage pool goes read-only, a snapshot restore fails, or data is being migrated across storage pools.
---

# QNAP Snapshot Recovery Practical Guide

> Scope: QTS 5.x snapshot management and data recovery
> Use cases: large-scale data recovery, repairing a read-only storage pool, insufficient snapshot space

---

## 1. Core Space Limits of Snapshot Recovery

### 1.1 Hidden limits of thick-volume snapshot restores

**Key principle (many users do not know this):**

Snapshot files are stored inside the storage pool and consume real disk space in the pool, but that space is **not visible** in the QTS storage UI. Even if the UI shows "plenty of free space", the restore may still fail.

```text
Example scenario:
- Thick volume total capacity: 10T
- Displayed free space: 7T
- Snapshot data to restore: 3T
- Result: restore fails!

Reason: the snapshots themselves occupy part of the space,
so the thick volume's actual net free space < the displayed free space.
When restoring into the same storage pool, the space the data needs to be written back to is already occupied by snapshots.
```

**Conclusion:** a thick-volume snapshot cannot be restored into the storage pool it lives in; it must be restored to another storage pool or another disk.

### 1.2 Storage pool goes read-only

When snapshot data fills the thick volume's free space, the storage pool automatically switches to **read-only mode**:
- Files can be read, but nothing can be written
- `df -h` still appears to show free space, but writes fail

---

## 2. Cross-Storage-Pool Recovery Flow

### 2.1 Decide whether cross-pool recovery is needed

```sh
# View storage pool status
df -h
/usr/sbin/lvm lvs 2>/dev/null
/usr/sbin/lvm vgs 2>/dev/null

# View snapshot usage
/usr/sbin/lvm lvs 2>/dev/null | grep snap

# View RAID status
cat /proc/mdstat
```

**Criteria:**
- Free space on the target storage pool < size of the data to restore → cross-pool recovery is needed
- Storage pool is in read-only mode → cross-pool recovery is required

### 2.2 Cross-pool data migration steps

```sh
# 1. Confirm the target storage pool (CACHEDEV2_DATA) has enough space
df -h /share/CACHEDEV2_DATA/
du -sh /share/CACHEDEV1_DATA/<target-directory>/ 2>/dev/null

# 2. First delete snapshots on the target storage pool so writes do not fill up the target pool
# (via the QTS GUI: Storage & Snapshots → Snapshots → delete old snapshots)

# 3. Copy from the source storage pool's snapshot access directory to the target storage pool
# Snapshot contents are reached through the snapshot access point
ls /share/CACHEDEV1_DATA/.snapshot/ 2>/dev/null
ls /share/<share-name>/.snapshot/ 2>/dev/null

# Migrate with cp (note: preserve permissions)
cp -a /share/<share-name>/.snapshot/<snapshot-name>/<subdirectory>/ \
       /share/CACHEDEV2_DATA/<target-directory>/

# Or use rsync (resumable, safer)
rsync -av --progress \
       /share/<share-name>/.snapshot/<snapshot-name>/<subdirectory>/ \
       /share/CACHEDEV2_DATA/<target-directory>/
```

### 2.3 Delete snapshots to lift the read-only restriction

After the data migration finishes, delete all snapshots on the source storage pool to clear read-only mode:

**Via the QTS GUI (recommended):**
1. Storage & Snapshots → Snapshots → Snapshot Vault
2. Select the corresponding shared folder
3. Delete all snapshots
4. Wait for the operation to finish

**Note:** deleting snapshots is irreversible; confirm the data migration is complete before doing it.

### 2.4 Remount the storage pool (clear read-only mode)

After the snapshots are deleted, repair the read-only storage pool with these steps:

```sh
# 1. Re-initialize LVM (remounts the storage pool)
/etc/init.d/init_lvm.sh

# 2. Wait for the mount to finish (usually 10-30 seconds)

# 3. Verify the mount state
df -h | grep share
mount | grep CACHEDEV
```

### 2.5 File system check (the most critical step)

After the storage pool is remounted, run a file system check in the QTS GUI:

```text
[Storage & Snapshots]
  → right-click the disk name under the storage pool (thick volume / thin volume)
  → Manage
  → Action
  → Check File System
```

**After the check completes, the read-only attribute clears automatically.**

---

## 3. Converting a Thick Volume to a Thin Volume (preventing this problem from recurring)

### 3.1 Why conversion is recommended

With snapshots enabled on a thick volume:
- Snapshots keep consuming storage pool space
- Free space looks sufficient while the actual net space keeps shrinking
- Restoring large amounts of data easily triggers read-only mode again

A thin volume:
- Allocates space on demand, with no up-front reservation
- Gives more flexible snapshot space management
- Has fewer space limits when restoring data

### 3.2 How to convert

**Convert via the QTS GUI (fast, no data loss):**
```text
Storage & Snapshots → Storage → Storage Pool
  → right-click the corresponding volume
  → Convert to Thin Volume
  → Confirm the conversion
```

**Notes:**
- Converting a thick volume to a thin volume is very fast (usually a few minutes)
- The volume stays usable during conversion, with no impact on reads and writes
- Existing data is fully preserved after conversion
- Important: confirm there is enough free space in the storage pool before converting

---

## 4. Practical Summary: Large-Scale Data Recovery Checklist

Confirm before recovery:

```text
[ ] Free space on the target storage pool > size of the data to restore × 1.5 (leave headroom)
[ ] Old snapshots on the target storage pool have been cleaned up (to prevent filling it)
[ ] A spare storage path is ready (if there is another storage pool)
[ ] Do not try to restore large amounts of data into the same storage pool that holds the snapshots
[ ] After recovery, run a file system check from the QTS GUI
```

Check after recovery:
```text
[ ] df -h confirms the free space is as expected
[ ] Spot-check a few files at random to confirm the contents are intact
[ ] Confirm read-only mode is cleared (try creating a test file)
[ ] Convert the thick volume to a thin volume right away to avoid this problem recurring
```

---

## 5. Safety Requirements

- Querying snapshot status: read-only, no confirmation needed
- Deleting snapshots: must confirm (irreversible; once deleted you cannot restore to that point in time)
- Cross-pool data migration: must confirm (the operation takes a long time and affects NAS performance)
- File system check: recommended via the GUI (safer and more reliable)
- Repairing a read-only storage pool: must confirm, as it involves storage-layer operations
