---
name: qnap-backup
description: QNAP NAS backup strategy, HBS3 (Hybrid Backup Sync) usage, snapshot management, the 3-2-1 backup rule, RTRR sync, and cloud backup configuration.
---

# QNAP Backup and Data Protection

> Scope: QTS 5.x / 4.5.x backup management
> When to use: configuring backup jobs, snapshot management, data recovery, off-site backup strategy

---

## ⚠️ The First Rule of Backup

```text
RAID is not a backup!
RAID only protects against disk hardware failure. It does not protect against:
- Ransomware (Deadbolt and similar encrypt all disks at once)
- Accidental deletion
- Fire/flood (an off-site backup is needed)
- Storage controller failure
- Data corruption caused by software bugs

The 3-2-1 rule: 3 copies, 2 types of media, 1 off-site
```

---

## 1. QNAP Backup System Overview

| Tool | Purpose | Recommended for |
|---|---|---|
| HBS3 (Hybrid Backup Sync) | Backup/sync/restore, supports the cloud and remote NAS | The main tool for daily backup |
| Snapshot | Point-in-time recovery, protection against ransomware | Use together with HBS3; not a replacement |
| RTRR | QNAP-to-QNAP real-time sync | Real-time sync between two units |
| USB backup | Back up to external USB storage | Simple local backup |

---

## 2. HBS3 Quick Check

```sh
# Check whether HBS3 is installed
/sbin/getcfg HybridBackup Enable -f /etc/config/qpkg.conf 2>/dev/null

# Get the HBS3 install path
QPKG_NAME="HybridBackup"
QPKG_DIR=$(/bin/sed -nr ":s /^\[$QPKG_NAME\]/ b o; n; b s; :o n; /^\[/ q; /^Install_Path[ ]*=/ {s/.*=[ ]*// p; q;} b o;" "/etc/config/qpkg.conf")
ls "${QPKG_DIR}" 2>/dev/null

# View the HBS3 logs
ls /share/*/HybridBackup/log/ 2>/dev/null | head
find /share -path "*/HybridBackup/log/*" -name "*.log" 2>/dev/null | head -5
```

---

## 3. Recommended 3-2-1 Backup Strategy Configuration

```text
Recommended strategy (home / small business):

Copy 1: the NAS itself (production data)
Copy 2: a local external hard drive or a second NAS (HBS3 backup job)
Copy 3: cloud storage (HBS3 → Amazon S3 / Google Drive / Dropbox, etc.)

Point-in-time protection (additional):
- Enable snapshots on the NAS (daily snapshots, kept for 7-30 days)
- Snapshots + external backup = the strongest protection
```

---

## 4. Querying HBS3 Backup Job Status (SSH)

```sh
# Judge the backup status from the logs
find /share -name "*.hbslog" -mtime -1 2>/dev/null | head -10

# View HBS-related entries in the system log
grep -i 'HybridBackup\|HBS\|backup' /var/log/messages | tail -30

# Query job status through the API (if curl is available)
# Note: the API needs a login token; it is usually easier to look in the QTS web interface
```

**It is usually recommended to check HBS3 job status through the QTS GUI:**
- HBS3 → Backup & Restore → Job list → view the most recent run status
- Green = success, red = failure, yellow = warning

---

## 5. QNAP-to-QNAP Backup (RTRR)

**When to use:** real-time or scheduled backup between two QNAP NAS units

**Configuration steps:**
1. Target NAS: HBS3 → Services → enable RTRR Server
2. Source NAS: HBS3 → Backup & Restore → create a new job → Remote NAS
3. Enter the target NAS's IP, port (default 8899), and account and password
4. Select the RTRR protocol
5. Set the source folder and the target path
6. Set the schedule (real-time / hourly / daily)

```sh
# Check the RTRR service status
ss -tlnp | grep 8899
/etc/init.d/rtrrd status 2>/dev/null
```

---

## 6. Snapshot Management

### 6.1 Snapshot status queries

```sh
# View the snapshot list
ls /share/.snapshot/ 2>/dev/null
ls /.snapshots/ 2>/dev/null

# View the snapshots of a share
ls /share/<share-name>/.snapshot/ 2>/dev/null | grep GMT

# LVM snapshot query (QTS underlying layer)
/usr/sbin/lvm lvs 2>/dev/null | grep snap
```

### 6.2 Snapshot considerations

**Experience from forum users:**
```text
- A snapshot is not itself a backup (it lives on the same physical storage)
- A ransomware attack may not affect snapshots immediately, which gives a time window for recovery
- QTS 5.2 Security Center can automatically trigger a snapshot when it detects large-scale file encryption
- Snapshots use storage space, so the retention count needs to be set sensibly
- Snapshot retention policy: 1 per day, kept for 7 days; 1 per week, kept for 4 weeks is recommended
```

### 6.3 Restore from a snapshot (GUI path)

```text
Storage & Snapshots → Snapshot → Snapshot Vault
→ select the shared folder → view snapshots → select the point in time → Restore
```

---

## 7. Cloud Backup Configuration (Cloud Services Supported by HBS3)

Main cloud services supported by HBS3:
- Amazon S3
- Amazon Glacier
- Google Drive
- Dropbox
- OneDrive
- Backblaze B2
- Azure Blob Storage
- S3-compatible services (such as Wasabi, Cloudflare R2)

```sh
# Check the HBS3 version (affects which cloud services are supported)
QPKG_NAME="HybridBackup"
QPKG_DIR=$(/bin/sed -nr ":s /^\[$QPKG_NAME\]/ b o; n; b s; :o n; /^\[/ q; /^Install_Path[ ]*=/ {s/.*=[ ]*// p; q;} b o;" "/etc/config/qpkg.conf")
cat "${QPKG_DIR}/version.txt" 2>/dev/null || cat "${QPKG_DIR}/config/version" 2>/dev/null
```

**About the QuDedup deduplication feature:**
- HBS3 comes with QuDedup block-level deduplication
- It can reduce backup size by 75% (test data)
- Deduplicated data is stored in the `.qdff` format
- The QuDedup Extract Tool is needed to restore without a NAS

---

## 8. USB External Backup

```sh
# Check the connected USB devices
lsblk | grep -E 'usb|sdb|sdc'
mount | grep /dev/sd[b-z]

# USB storage mount paths
ls /share/USB_*/  2>/dev/null
ls /share/External*/  2>/dev/null
```

**Best practice (from forum users):**
```text
1. Connect the USB storage and wait for the mount to finish (usually within 30 seconds)
2. Confirm the mount: ls /share/USB_*/
3. Run the HBS3 backup job (back up to local → select the USB device)
4. When the job is done, click "Eject" and wait for the safe eject
5. Unplug the USB only after the eject is confirmed complete (do not just pull it out)
```

---

## 9. Backup Verification

**Verify regularly that backups are usable (very important, and many users overlook it):**

```sh
# Restore a random file from a snapshot to verify
# (safer to do through the QTS GUI)

# Check the HBS3 job logs for errors
find /share -path "*/HybridBackup/log/*.log" 2>/dev/null | while read f; do
    echo "=== ${f} ==="
    grep -iE 'error|fail|warning' "${f}" | tail -10
done
```

**Recommendation:** each quarter, restore a few random files from the backup to verify its integrity. "A backup that has never been tested is the same as no backup."

---

## 10. Troubleshooting Common Backup Problems

### 10.1 HBS3 job failure

```sh
# View HBS3-related logs
grep -i 'HybridBackup\|hbs3' /var/log/messages | tail -30

# Check storage space
df -h
df -h /share/

# Check whether the target storage is reachable
ping -c 3 <target-NAS_IP>
curl -I --connect-timeout 5 <cloud-storage-URL> 2>/dev/null | head -5
```

Common causes:
- Insufficient space on the target storage
- Network connection dropped (cloud backup)
- The target NAS service is not started
- Expired credentials (cloud service API key updated)

### 10.2 Extremely slow sync speed

```sh
# Check the network speed
iperf3 -c <target-IP> 2>/dev/null || echo "iperf3 is not available"

# Check disk I/O
iostat -x 5 3
```

**HBS3 speed optimization (from community suggestions):**
- Turn on TCP BBR (HBS3 advanced settings)
- Schedule backups for low-load times (late at night)
- Avoid large file transfers at the same time as backups

---

## 11. Safety Requirements

- Querying backup status: read-only, no confirmation needed
- Deleting backup versions/snapshots: must confirm
- Changing backup job configuration: inform the user
- Clearing HBS3 job history: must confirm
