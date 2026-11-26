---
name: qnap-storage
description: QNAP QTS storage structure, shared folders, disk space analysis, file operations, permission management, snapshot queries, and disk health check rules.
---

# QNAP Storage and File Management

> Scope: QTS 5.x shared folders, storage pools, disk management
> When to use: file operations, space analysis, permission management, media organization, snapshot queries

---

## 1. QNAP Storage Architecture

```text
Physical disks (/dev/sda, /dev/sdb, ...)
  └─ RAID array (/dev/md0, /dev/md1, ...)
       └─ Storage pool (LVM Volume Group)
            └─ Logical volume (LVM Logical Volume)
                 └─ Shared folder (mounted at /share/<name>/)
                      └─ .snapshot/   Snapshot access point
                      └─ @Recycle/    Recycle Bin
                      └─ @tmp/        Temporary directory
```

Common mount patterns:

```text
/share/CACHEDEV1_DATA/   Storage pool 1 root directory
/share/CACHEDEV2_DATA/   Storage pool 2 root directory
/share/<share-name>/     Shared access entry point (symlink)
```

**Note:** Deleting anything under /share/CACHEDEV*_DATA/.qpkg will corrupt the installed QPKG apps.

---

## 2. Storage Status Queries

```sh
# Overall disk space
df -h
df -h | grep share

# Storage pool details
df -h /share/CACHEDEV1_DATA/
df -h /share/CACHEDEV2_DATA/

# LVM information (storage pool / volume details)
/usr/sbin/lvm lvs 2>/dev/null
/usr/sbin/lvm vgs 2>/dev/null
/usr/sbin/lvm pvs 2>/dev/null

# RAID status
cat /proc/mdstat

# Mounts
mount | grep share
```

---

## 3. Disk Space Analysis

```sh
# Find large directories (shared root directories)
du -sh /share/*/ 2>/dev/null | sort -rh | head -20

# Find large files
find /share/<share-name>/ -type f -size +1G 2>/dev/null | \
  xargs -I{} du -sh {} 2>/dev/null | sort -rh | head -20

# Find very large files (>10GB)
find /share/ -type f -size +10G 2>/dev/null

# Count the distribution of file types
find /share/<share-name>/ -type f 2>/dev/null | \
  awk -F. '{print tolower($NF)}' | sort | uniq -c | sort -rn | head -20

# Find empty directories
find /share/<share-name>/ -type d -empty 2>/dev/null

# Find recently modified files (within 7 days)
find /share/<share-name>/ -type f -mtime -7 2>/dev/null | head -30

# Recycle Bin usage
for share_dir in /share/*/; do
    recycle="${share_dir}@Recycle"
    if [ -d "${recycle}" ]; then
        size=$(du -sh "${recycle}" 2>/dev/null | cut -f1)
        echo "${recycle}: ${size}"
    fi
done
```

---

## 4. File Operations

### 4.1 Safe copy and move

```sh
# Copy with progress
cp -v source_file target_file
cp -av /share/source_dir/ /share/target_dir/

# rsync (recommended for large numbers of files)
rsync -avh --progress /share/source/ /share/target/

# rsync with checksum (ensures data integrity)
rsync -avhc --progress /share/source/ /share/target/

# Move a file
mv /share/source/file.mkv /share/target/

# Bulk move (same storage pool, completes instantly)
find /share/incoming/ -name "*.mkv" -exec mv {} /share/movies/ \;
```

**Note:** Confirm before any bulk file operation, and show a preview of the first few entries first.

### 4.2 File search

```sh
# Search by name (case-sensitive)
find /share/<share-name>/ -name "*.mp4" 2>/dev/null

# Search by name (case-insensitive)
find /share/<share-name>/ -iname "*.MP4" 2>/dev/null

# Search by time (modified within 7 days)
find /share/<share-name>/ -type f -mtime -7 2>/dev/null

# Search by size
find /share/<share-name>/ -type f -size +4G 2>/dev/null
find /share/<share-name>/ -type f -size -100k 2>/dev/null

# Content search
grep -r "keyword" /share/<share-name>/ --include="*.txt" 2>/dev/null
grep -rl "keyword" /share/<share-name>/ 2>/dev/null  # Show file names only
```

### 4.3 Bulk rename (preview first, then run)

```sh
# Preview (no changes)
find /share/photos/ -name "*.jpeg" 2>/dev/null | head -10

# Run the rename
find /share/photos/ -name "*.jpeg" | while read f; do
    mv "${f}" "${f%.jpeg}.jpg"
done

# Add a prefix
for f in /share/incoming/*.mp4; do
    [ -f "${f}" ] || continue
    mv "${f}" "/share/incoming/2026_$(basename "${f}")"
done
```

---

## 5. Permission Management

```sh
# View permissions (read-only query)
ls -la /share/<share-name>/
stat /share/<share-name>/<file-name>
getfacl /share/<share-name>/<file-name> 2>/dev/null

# Change permissions (must confirm before running)
chmod 755 /share/<share-name>/dirname
chmod 644 /share/<share-name>/file.txt
chmod -R 755 /share/<share-name>/dirname/   # Recursive, wide impact

# Change owner (must confirm before running)
chown admin:administrators /share/<share-name>/newfile
chown -R admin:administrators /share/<share-name>/  # Recursive, wide impact
```

**About QNAP permissions:**
- QTS uses a mixed permission system of POSIX ACL + Windows ACL
- Manage shared folder permissions through the QTS web interface (Privilege → Shared Folders)
- `chmod` over SSH changes only POSIX permissions and does not affect Windows ACL

---

## 6. Disk Health Checks

```sh
# List disks
lsblk
hdparm -I /dev/sda | grep -E 'Model|Serial|Firmware|capacity'

# SMART health check
smartctl -H /dev/sda 2>/dev/null    # Quick health summary
smartctl -a /dev/sda 2>/dev/null    # Full SMART information

# Check all disks in bulk
for disk in /dev/sd[a-z]; do
    [ -b "${disk}" ] || continue
    model=$(hdparm -I "${disk}" 2>/dev/null | grep 'Model' | awk -F: '{print $2}' | xargs)
    health=$(smartctl -H "${disk}" 2>/dev/null | grep 'overall-health' | awk '{print $NF}')
    hours=$(smartctl -A "${disk}" 2>/dev/null | awk '/^  9/{print $10}')
    echo "${disk}: ${model} | Health: ${health} | Power-on hours: ${hours}h"
done
```

**Note:** smartctl may not be at the standard path on QTS. If it does not exist, call it from `${QPKG_ROOT}/tools/`.

---

## 7. Snapshot Queries

```sh
# List all snapshot directories
ls /share/.snapshot/ 2>/dev/null
ls /.snapshots/ 2>/dev/null

# View the snapshots of a specific share
ls /share/<share-name>/.snapshot/ 2>/dev/null | grep GMT

# LVM snapshots
/usr/sbin/lvm lvs 2>/dev/null | grep snap

# Space used by snapshots
du -sh /share/.snapshot/ 2>/dev/null
```

**Restore files from a snapshot:**
```sh
# Restore through the GUI (recommended)
# Storage & Snapshots → Snapshot → Snapshot Vault → select the share → select the point in time → Restore

# Access files in a snapshot directly over SSH (read-only)
ls /share/<share-name>/.snapshot/
cp /share/<share-name>/.snapshot/<snapshot-name>/path/to/file /share/<share-name>/path/to/restored_file
```

---

## 8. Recycle Bin Management

```sh
# View Recycle Bin contents
ls -la /share/<share-name>/@Recycle/
du -sh /share/<share-name>/@Recycle/

# View the Recycle Bin size of all shares
for share_dir in /share/*/; do
    recycle="${share_dir}@Recycle"
    if [ -d "${recycle}" ]; then
        size=$(du -sh "${recycle}" 2>/dev/null | cut -f1)
        echo "${recycle}: ${size}"
    fi
done
```

**You must confirm before emptying the Recycle Bin:**
```sh
# List the contents (preview)
ls -la /share/<share-name>/@Recycle/ | head -20
du -sh /share/<share-name>/@Recycle/

# Run only after confirmation (user confirmation required)
# rm -rf /share/<share-name>/@Recycle/*  <- confirm before running
```

---

## 9. NFS Disk Quota Queries

```sh
repquota /share/CACHEDEV1_DATA/ 2>/dev/null
quota -u admin 2>/dev/null
quota -u <username> 2>/dev/null
```

---

## 10. Remounting Storage Pools (Semi-forbidden service, not a recommended operation)
```bash
#/etc/init.d/init_lvm.sh
```
Running this command unmounts all storage pools and mounts them again, which disrupts running services and tasks while it happens.
Do not run this command unless necessary. Run it only when the user is recovering data and the storage pool shows abnormalities, so that the pools must be reloaded with this command,
or when the user has determined that the real source of the problem is the storage pool, and only after telling the user the risks and asking and confirming with them multiple times.

## 10. Safety Requirements

- Treat the data under `/share/` as the user's core data
- **You must confirm** before deleting, bulk moving, changing permissions, or extracting with overwrite
- Prefer read-only checks first, then decide whether to modify
- Do not format disks, write to LVM, or change RAID
- Before any recursive operation (-R/--recursive), tell the user the scope of the impact
- Before emptying the Recycle Bin, list its size and wait for the user's confirmation
