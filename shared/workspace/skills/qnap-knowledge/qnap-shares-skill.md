---
name: qnap-shares
description: QNAP QTS shared folder, SMB, NFS, FTP, and WebDAV configuration queries, troubleshooting, and access diagnostics. Includes common problems and community solutions.
---

# QNAP Shared Folder Management

> Scope: QTS 5.x shared folder configuration, SMB/NFS/WebDAV/FTP access
> When to use: querying share configuration, troubleshooting access permissions, diagnosing connection problems

---

## 1. Shared Folder Information Queries

```sh
# List all shared folders (filtering out system directories)
ls -la /share/ | grep -v CACHEDEV | grep -v total | grep -v '^\.'

# View the share configuration in SMB
grep -A 5 '^\[' /etc/config/smb.conf | grep -E '^\[|path\s*=' | head -60

# Disk usage of each share
df -h | grep /share
du -sh /share/*/ 2>/dev/null | sort -rh | head -20

# List all configuration sections through getcfg
/sbin/getcfg -f /etc/config/smb.conf -a | head -100
```

---

## 2. Detailed SMB / Samba Diagnostics

### 2.1 Service status check

```sh
# Service status
/etc/init.d/smbd status 2>/dev/null
ps aux | grep smbd | grep -v grep

# Port listening
ss -tlnp | grep -E ':139|:445'

# Current connections
smbstatus 2>/dev/null | head -50

# Configuration validation
testparm 2>/dev/null | head -50
```

### 2.2 Viewing the configuration file

```sh
# Global configuration
cat /etc/config/smb.conf | head -50

# View all share definitions
grep -E '^\[|path|valid users|write list|read only|guest ok' /etc/config/smb.conf

# View the configuration of a specific share
awk '/^\[target_share_name\]/,/^\[/' /etc/config/smb.conf
```

### 2.3 Troubleshooting common SMB problems

**Problem: Windows cannot connect to the share**

```sh
# Check in order
echo "1. Service status:"
/etc/init.d/smbd status 2>/dev/null | head -3

echo "2. Port listening:"
ss -tlnp | grep ':445'

echo "3. Firewall:"
iptables -L INPUT -n | grep -E '445|139'

echo "4. Share path:"
ls -la /share/<share-name>/ 2>/dev/null | head -5

echo "5. Logs:"
tail -20 /var/log/messages | grep -iE 'smb|samba|winbind|access denied'
```

**Problem: insufficient permissions, "Access Denied"**
```sh
# Check file permissions
ls -la /share/<share-name>/problematic_file
stat /share/<share-name>/problematic_file
getfacl /share/<share-name>/problematic_file 2>/dev/null

# Check the user permissions in the Samba configuration
grep -A 20 '^\[<share-name>\]' /etc/config/smb.conf

# Note: QTS uses mixed POSIX + Windows ACL permissions
# Changing them through the GUI is recommended: Privilege → Shared Folders → Edit Permissions
```

**Problem: Word/Excel files report "Access Denied" (a frequent forum problem)**
```text
Cause: Office files need to create temporary files when saving.
      If Samba is configured with "oplocks" or the Windows ACL has a conflict,
      this problem appears.
Solution (verified by the community):
1. Through QTS GUI → Control Panel → Network & File Services → Advanced Options
   → turn off "Enable Oplocks" (opportunistic locking)
2. Or add this to smb.conf (manage it through the GUI; avoid editing it directly)
   oplocks = no
   level2 oplocks = no
```

---

## 3. NFS Share Diagnostics

```sh
# Service status
/etc/init.d/nfsd status 2>/dev/null
ps aux | grep nfsd | grep -v grep

# Port listening
ss -tlnp | grep ':2049'
rpcinfo -p localhost 2>/dev/null | grep nfs

# View the exported NFS shares
showmount -e localhost 2>/dev/null
exportfs -v 2>/dev/null

# NFS configuration
cat /etc/config/nfs.conf 2>/dev/null

# Logs
tail -30 /var/log/messages | grep -iE 'nfs|rpc|mountd'
```

**NFS mount examples (run on the client):**
```sh
# Linux client
mount -t nfs <NAS_IP>:/share/<share-name> /mnt/nfs_mount

# macOS client
mount -t nfs -o resvport <NAS_IP>:/share/<share-name> /Volumes/nfs_mount
```

---

## 4. FTP Service Diagnostics

```sh
# Service status
/etc/init.d/ftpd status 2>/dev/null
ps aux | grep ftpd | grep -v grep

# Port listening
ss -tlnp | grep ':21'

# FTP configuration
cat /etc/config/vsftpd.conf 2>/dev/null | head -40
cat /etc/config/pure-ftpd.conf 2>/dev/null | head -40

# Logs
tail -30 /var/log/messages | grep -iE 'ftp|vsftpd|pure-ftpd'
```

**FTP security recommendations:**
- Do not expose FTP to the public internet (it transmits in plaintext)
- Use FTPS (FTP over SSL) or switch to SFTP (SSH file transfer)
- Set the FTP passive mode port range (Control Panel → FTP Service)

---

## 5. WebDAV Service

```sh
# View the web server status
/etc/init.d/Qthttpd status 2>/dev/null || \
/etc/init.d/apache status 2>/dev/null || \
ps aux | grep -E 'nginx|apache|httpd|Qthttpd' | grep -v grep

# Port listening (WebDAV shares the HTTP/HTTPS ports)
ss -tlnp | grep -E ':80|:443|:8080'
```

**WebDAV access address format:**
```text
http://<NAS_IP>:8080/WebDAV/<share-name>/
https://<NAS_IP>/WebDAV/<share-name>/
```

---

## 6. Shared Folder Permission Diagnostics

### 6.1 The QNAP permission system

```text
QTS permission layers (from highest to lowest):
1. Shared folder permissions (QTS ACL) → control who can access the whole share
2. File system permissions (POSIX/Windows ACL) → control file/directory-level access
3. Network protocol permissions (SMB guest, NFS client restrictions)

All three layers must allow access before a user can access it normally.
```

### 6.2 Permission troubleshooting flow

```sh
# Step 1: confirm the shared folder exists
ls -la /share/ | grep <share-name>

# Step 2: check the directory permissions
ls -la /share/<share-name>/
stat /share/<share-name>/

# Step 3: check the ACL (if getfacl is available)
getfacl /share/<share-name>/ 2>/dev/null

# Step 4: check the Samba user permission configuration
grep -A 20 "^\[$(echo <share-name> | tr '[:lower:]' '[:upper:]')\]" /etc/config/smb.conf
grep -A 20 "^\[<share-name>\]" /etc/config/smb.conf

# Step 5: view the access logs
tail -30 /var/log/messages | grep -iE 'denied|access|permission|<username>'
```

---

## 7. Common Problems Connecting to QNAP from macOS

**Problem: the NAS does not show up in Finder**
```text
Cause: a problem with SMB network discovery (Bonjour/mDNS)
Fix:
1. Finder → Go → Connect to Server → enter smb://NAS_IP/share-name
2. Or enable AFP in QTS (being gradually removed from QTS 5.x)
3. Check that the NAS and the Mac are on the same network segment
```

**Problem: NFS mount permission problems on macOS**
```sh
# On macOS, -o resvport is needed when mounting NFS
sudo mount -t nfs -o resvport <NAS_IP>:/share/<share-name> /Volumes/mount_point

# The NFS configuration must allow privileged ports
# QTS GUI → NFS Service → allow connections from non-standard ports
```

---

## 8. Quotas and the Recycle Bin

```sh
# View disk quotas
repquota /share/CACHEDEV1_DATA/ 2>/dev/null
quota -u admin 2>/dev/null

# View the Recycle Bin size of all shares
for share_dir in /share/*/; do
    recycle="${share_dir}@Recycle"
    [ -d "${recycle}" ] && \
        printf "%-40s %s\n" "${recycle}" "$(du -sh "${recycle}" 2>/dev/null | cut -f1)"
done

# Empty the Recycle Bin (must confirm before running)
# rm -rf /share/<share-name>/@Recycle/*
```

---

## 9. Safety Requirements

- Querying share configuration: read-only, no confirmation needed
- Changing share permissions: must confirm; it affects all users with access
- Emptying the Recycle Bin: must confirm; it cannot be undone
- Restarting the Samba/NFS service: must confirm; it disconnects all current connections
- Modifying smb.conf: high risk; do it through the GUI
