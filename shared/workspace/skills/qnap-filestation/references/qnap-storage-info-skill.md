# File Station Reference 09 — System Storage Info, ISO Mounting, Remote Connections

> Base API URL: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`

---

## 1. Storage Info

### 1. Get all storage info (get_storage_info)

```bash
GET ?func=get_storage_info
  &sid=${sid}
```

**Response**
```json
{
  "status": 1,
  "datas": [
    {
      "share": "DataVol1",
      "label": "DataVol1",
      "path": "/share/DataVol1",
      "type": "volume",           // volume / external / iso / remote
      "fs": "ext4",               // File system type
      "total": 4398046511104,     // Total capacity (bytes)
      "used": 1073741824,         // Used (bytes)
      "free": 4397083893760,      // Free (bytes)
      "usage_percent": 0.02,
      "status": "ready",          // ready / degraded / error
      "is_encrypted": 0,
      "is_locked": 0
    },
    {
      "share": "homes",
      "label": "homes",
      "path": "/share/homes",
      "type": "volume",
      "total": 1099511627776,
      "used": 52428800,
      "free": 1099459199000,
      "usage_percent": 0.05
    }
  ]
}
```

**Storage types (type)**

| Value | Description |
|----|------|
| `volume` | Internal storage volume (RAID/single disk) |
| `external` | USB/eSATA external storage |
| `iso` | Mounted ISO file |
| `remote` | Remote network storage |

### 2. Get storage info for a single shared folder

```bash
GET ?func=get_share_info
  &sid=${sid}
  &path=${shared_folder_path}
```

**The response format is the same as above, but only the specified share is returned.**

---

## 2. Hostname and External IP

### 1. Get the NAS hostname (get_hostname)

```bash
GET ?func=get_hostname
  &sid=${sid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "hostname": "QNAP-TS670",
    "domain": "local",
    "fqdn": "QNAP-TS670.local"
  }
}
```

### 2. Get the external IP address (get_external_ip)

```bash
GET ?func=get_external_ip
  &sid=${sid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "external_ip": "203.0.113.42",
    "ip_type": "IPv4",             // IPv4 / IPv6
    "ddns_hostname": "mynas.myqnapcloud.com"
  }
}
```

---

## 3. Mount/Unmount ISO Files

### 1. Mount an ISO (mount_iso)

> Mount an ISO file on the NAS as a virtual optical drive, and browse it in File Station like a regular folder.

```bash
GET ?func=mount_iso
  &sid=${sid}
  &path=${full_ISO_file_path}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "mount_path": "/share/QNAP_ISO/ubuntu-22.04.iso",
    "label": "Ubuntu 22.04 LTS amd64"
  }
}
```

### 2. Unmount an ISO (umount_iso)

```bash
GET ?func=umount_iso
  &sid=${sid}
  &path=${ISO_mount_path}
```

**Response**
```json
{ "status": 1 }
```

### 3. List mounted ISOs (list_iso)

```bash
GET ?func=list_iso
  &sid=${sid}
```

**Response**
```json
{
  "status": 1,
  "datas": [
    {
      "path": "/share/homes/admin/ubuntu.iso",
      "mount_path": "/share/QNAP_ISO/ubuntu.iso",
      "label": "Ubuntu 22.04",
      "size": 1288490188
    }
  ]
}
```

---

## 4. Remote Connection Management (Remote Connection)

> Allows mounting remote SMB/NFS network paths into the NAS file system.

### 1. List remote connections (list_remote_connection)

```bash
GET ?func=list_remote_connection
  &sid=${sid}
```

**Response**
```json
{
  "status": 1,
  "datas": [
    {
      "id": "rc_001",
      "name": "Office NAS",
      "protocol": "smb",          // smb / nfs / ftp / webdav
      "host": "192.168.2.100",
      "port": 445,
      "path": "/share/backup",
      "mount_path": "/share/RemoteConn/Office NAS",
      "status": "connected",       // connected / disconnected / error
      "username": "backup_user",
      "auto_connect": 1
    }
  ]
}
```

### 2. Create a remote connection (create_remote_connection)

```bash
POST ?func=create_remote_connection
  &sid=${sid}

POST Body (JSON):
{
  "name": "Remote Backup Server",
  "protocol": "smb",            // smb / nfs / ftp / webdav
  "host": "192.168.2.200",
  "port": 445,
  "path": "/backup",
  "username": "backup_user",
  "password": "secret",
  "auto_connect": 1,
  "mount_path": "/share/RemoteConn/backup_server"
}
```

**Default protocol ports**

| Protocol | Default port |
|------|---------|
| SMB | 445 |
| NFS | 2049 |
| FTP | 21 |
| WebDAV | 80 (HTTP) / 443 (HTTPS) |

**Response**
```json
{
  "status": 1,
  "datas": {
    "id": "rc_002",
    "mount_path": "/share/RemoteConn/backup_server"
  }
}
```

### 3. Connect/disconnect a remote connection (connect_remote / disconnect_remote)

```bash
GET ?func=connect_remote
  &sid=${sid}
  &id=${connection_id}

GET ?func=disconnect_remote
  &sid=${sid}
  &id=${connection_id}
```

### 4. Delete a remote connection (delete_remote_connection)

```bash
GET ?func=delete_remote_connection
  &sid=${sid}
  &id=${connection_id}
```

---

## 5. Network Share Access (External SMB/NFS)

### 1. List external SMB hosts (list_smb_hosts)

```bash
GET ?func=list_smb_hosts
  &sid=${sid}
  &start=0
  &limit=50
```

### 2. List SMB shares (list_smb_shares)

```bash
GET ?func=list_smb_shares
  &sid=${sid}
  &host=${hostname_or_IP}
  &username=${username}
  &password=${password}
```

**Response**
```json
{
  "status": 1,
  "datas": [
    { "name": "backup", "type": "Disk" },
    { "name": "media",  "type": "Disk" }
  ]
}
```

---

## 6. Python Storage Monitoring Example

```python
def get_disk_usage_summary(host, sid):
    """Get a usage summary for all storage volumes"""
    resp = requests.get(
        f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi",
        params={'func': 'get_storage_info', 'sid': sid}
    )
    data = resp.json()
    summary = []
    for vol in data.get('datas', []):
        total_gb = vol['total'] / (1024**3)
        used_gb  = vol['used']  / (1024**3)
        pct = vol.get('usage_percent', used_gb / total_gb) * 100
        summary.append({
            'name':    vol['share'],
            'total':   f"{total_gb:.1f} GB",
            'used':    f"{used_gb:.1f} GB",
            'percent': f"{pct:.1f}%",
            'warning': pct > 85    # Flag a warning above 85%
        })
    return summary

def check_low_disk_space(host, sid, threshold_pct=85):
    """Check whether any storage volume is about to fill up"""
    summary = get_disk_usage_summary(host, sid)
    warnings = [v for v in summary if v['warning']]
    return warnings
```
