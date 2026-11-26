# File Station Reference 06 — Share Links

> Base API URL: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`

---

## Share Link Overview

QNAP share links let you share files/folders on the NAS with external users through a public URL. They support:
- Expiry control (permanent / specified date / specified number of accesses)
- Password protection
- Upload permission (allow external users to upload to a shared folder)
- Separate view/download permissions
- Guest user management

---

## 1. Create a Share Link (create_share_link)

### Request
```bash
GET ?func=create_share_link
  &sid=${sid}
  &path=${full_path_of_file_or_folder}
  &type=${share_type}
  &expiry_type=${expiry_type}
  &expiry_date=${expiry_date}           # Required when expiry_type=1, format: YYYY-MM-DD
  &access_limit_count=${access_count}    # Required when expiry_type=2
  &password=${access_password}              # Optional, leave empty for no password
  &allow_upload=${0/1}              # 1=allow upload (folder type only)
  &notify_email=${notification_email}          # Optional, notify when someone accesses
  &access_enable_download=${0/1}   # 0=view only; 1=allow download
  &link_name=${link_name}             # Optional, custom name
```

**Share type (type)**

| Value | Description |
|----|------|
| `0` | File link (download link) |
| `1` | Folder link (browse link) |

**Expiry type (expiry_type)**

| Value | Description |
|----|------|
| `0` | Never expires |
| `1` | Expires after the specified date |
| `2` | Becomes invalid after the specified number of accesses |

### Response
```json
{
  "status": 1,
  "datas": {
    "link_id": "AbCdEfGhIjKl",
    "url": "https://yournas.myqnapcloud.com:443/share/AbCdEfGhIjKl",
    "short_url": "https://qnap.to/AbCdEfGhIjKl",
    "path": "/share/homes/admin/document.pdf",
    "created_time": 1700000000,
    "expiry_type": 0
  }
}
```

---

## 2. Update a Share Link (update_share_link)

### Request
```bash
GET ?func=update_share_link
  &sid=${sid}
  &link_id=${link_id}
  &expiry_type=${expiry_type}
  &expiry_date=${expiry_date}
  &access_limit_count=${access_count}
  &password=${new_password}
  &allow_upload=${0/1}
  &access_enable_download=${0/1}
```

### Response
```json
{ "status": 1 }
```

---

## 3. Delete a Share Link (delete_share_link)

### Request
```bash
GET ?func=delete_share_link
  &sid=${sid}
  &link_id=${link_id}
```

### Batch delete
```bash
GET ?func=delete_share_link
  &sid=${sid}
  &link_id0=${link_id1}
  &link_id1=${link_id2}
  &total=2
```

### Response
```json
{ "status": 1 }
```

---

## 4. List All Share Links (list_share_link)

### Request
```bash
GET ?func=list_share_link
  &sid=${sid}
  &start=0
  &limit=50
  &sort=created_time
  &order=DESC
```

### Response
```json
{
  "status": 1,
  "total": 3,
  "datas": [
    {
      "link_id": "AbCdEfGhIjKl",
      "url": "https://...",
      "path": "/share/homes/admin/document.pdf",
      "filename": "document.pdf",
      "ftype": "file",
      "created_time": 1700000000,
      "expiry_type": 1,
      "expiry_date": "2025-12-31",
      "access_count": 5,            // Number of times accessed
      "access_limit_count": 10,     // Maximum number of accesses (when type=2)
      "has_password": 1,
      "allow_upload": 0,
      "created_by": "admin"
    }
  ]
}
```

---

## 5. Get Share Link Member List (get_share_link_members)

> See who has access to a password-protected share link.

### Request
```bash
GET ?func=get_share_link_members
  &sid=${sid}
  &link_id=${link_id}
```

### Response
```json
{
  "status": 1,
  "datas": [
    {
      "member_id": "guest_001",
      "type": "guest",          // guest / user
      "name": "Guest 001",
      "access_count": 3,
      "last_access": 1700050000
    }
  ]
}
```

---

## 6. Download a File via a Share Link (no sid required)

> The API used when an external user accesses a share link (no NAS account needed).

### Request
```bash
GET http://IP:8080/cgi-bin/filemanager/utilRequest.cgi
  ?func=access_share_link
  &link_id=${link_id}
  &password=${password}     # Required if the link is password-protected
```

### Response
```json
{
  "status": 1,
  "datas": {
    "link_id": "AbCdEfGhIjKl",
    "filename": "document.pdf",
    "filesize": 204800,
    "download_url": "http://IP:8080/cgi-bin/filemanager/utilDownload.cgi?token=xxx",
    "allow_download": 1,
    "allow_upload": 0
  }
}
```

---

## 7. Upload a File via a Share Link (no sid required)

### Request
```bash
POST http://IP:8080/cgi-bin/filemanager/utilRequest.cgi
  ?func=upload_to_share_link
  &link_id=${link_id}
  &password=${password}

Content-Type: multipart/form-data
file = ${file_content}
```

---

## 8. Get the File List in a Share Link (get_share_link_items)

> For folder-type share links, list their contents.

### Request
```bash
GET ?func=get_share_link_items
  &link_id=${link_id}
  &password=${password}
  &dir=${subdirectory_path}   # Optional, browse a subfolder
  &start=0
  &limit=100
```

---

## 9. Get a Share Link File Thumbnail (share_link_thumbnail)

### Request
```bash
GET ?func=share_link_thumbnail
  &link_id=${link_id}
  &password=${password}
  &path=${file_path}
  &size=${small/medium/large}
```

---

## 10. Get Share Link File stat (share_link_stat)

### Request
```bash
GET ?func=share_link_stat
  &link_id=${link_id}
  &password=${password}
  &path=${file_path}
```

---

## 11. Python Share Link Management Example

```python
def create_temp_share_link(host, sid, path, days=7, password=None):
    """Create a share link that expires after N days"""
    from datetime import datetime, timedelta
    
    expiry_date = (datetime.now() + timedelta(days=days)).strftime('%Y-%m-%d')
    
    params = {
        'func': 'create_share_link',
        'sid': sid,
        'path': path,
        'type': 0 if '.' in path.split('/')[-1] else 1,  # Simple file/folder check
        'expiry_type': 1,
        'expiry_date': expiry_date,
        'access_enable_download': 1,
    }
    if password:
        params['password'] = password
    
    resp = requests.get(
        f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi", params=params
    )
    return resp.json()

def list_all_share_links(host, sid):
    """List all share links"""
    resp = requests.get(
        f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi",
        params={'func': 'list_share_link', 'sid': sid, 'limit': 200}
    )
    return resp.json().get('datas', [])

def cleanup_expired_links(host, sid):
    """Clean up all links that have passed their expiry"""
    links = list_all_share_links(host, sid)
    import time
    now = int(time.time())
    
    to_delete = []
    for link in links:
        if link.get('expiry_type') == 1:
            # Check whether it has expired (the date must be parsed)
            pass  # Handle according to the actual logic
    
    return to_delete
```
