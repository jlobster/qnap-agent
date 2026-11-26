# File Station Reference 04 — File Listing and Queries

> Base API URL: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`

---

## 1. Get the File/Folder List (get_list)

### Request
```bash
GET ?func=get_list
  &sid=${sid}
  &is_iso=${0/1}            # 0=regular file system; 1=mounted ISO content
  &node=${node_type}          # See below
  &dir=${directory_path}           # Directory to list
  &limit=${items_per_page}         # Default 100, max 1000
  &start=${offset}           # For pagination, default 0
  &sort=${sort_field}          # filename / mt / filesize / ftype / privilege
  &order=${sort_direction}         # ASC / DESC
  &hidden=1                 # 1=show hidden files; 0=do not show
  &dir_only=1               # 1=return folders only
  &pattern=${search_keyword}     # Filter by filename in the current directory
```

**node types**

| Value | Description |
|----|------|
| `share_root` | Root node, lists all shared folders |
| `share` | Contents of a specified shared folder |
| `recycle_root` | Recycle Bin root node (see 03-Recycle Bin.md) |
| `media` | Media folder |

### Response
```json
{
  "status": 1,
  "total": 156,               // Total number of files in the current directory
  "datas": [
    {
      "filename": "documents",
      "ftype": "dir",           // dir / file
      "filesize": 0,
      "mt": 1700000000,         // Last modified time (Unix timestamp)
      "ct": 1699000000,         // Creation time
      "path": "/share/homes/admin/documents",
      "is_shared": 0,           // Whether a share link has been created
      "privilege": "rwxr-xr-x", // Unix permission string
      "owner": "admin",
      "group": "administrators",
      "isReadOnly": 0,
      "isHidden": 0,
      "is_mountpoint": 0,
      "real_total": 45          // Total number of files in the folder (dir type only)
    },
    {
      "filename": "report.pdf",
      "ftype": "file",
      "filesize": 204800,
      "mt": 1700050000,
      "ct": 1700000000,
      "path": "/share/homes/admin/report.pdf",
      "media_type": "document", // image / video / audio / document / others
      "thumb_small": "/cgi-bin/filemanager/...?func=thumbnail&size=small&...",
      "is_shared": 1,
      "privilege": "rw-r--r--"
    }
  ]
}
```

### Full Response Field Reference

| Field | Type | Description |
|------|------|------|
| `filename` | string | File/folder name |
| `ftype` | string | `file` / `dir` |
| `filesize` | int | Size in bytes (0 for folders) |
| `mt` | int | Modified time (Unix timestamp) |
| `ct` | int | Creation time (Unix timestamp) |
| `path` | string | Full path |
| `privilege` | string | Unix permission string (e.g. `rw-r--r--`) |
| `owner` | string | File owner |
| `group` | string | Owning group |
| `media_type` | string | Media type category |
| `is_shared` | int | `1`=has a share link |
| `isReadOnly` | int | `1`=read-only |
| `isHidden` | int | `1`=hidden file |
| `is_mountpoint` | int | `1`=mount point |
| `real_total` | int | Total number of entries in the folder |
| `thumb_small/medium/large` | string | Thumbnail URL |

---

## 2. Get the Folder Tree (get_tree)

> Recursively gets the directory tree, suited to building a folder picker.

### Request
```bash
GET ?func=get_tree
  &sid=${sid}
  &node=${node_type}           # share_root / share / recycle_root / iso
  &is_iso=0
  &dir=${start_directory_path}
```

### Response
```json
{
  "status": 1,
  "datas": [
    {
      "text": "homes",
      "id": "/share/homes",
      "has_child": true,
      "children": [
        {
          "text": "admin",
          "id": "/share/homes/admin",
          "has_child": true
        }
      ]
    },
    {
      "text": "Public",
      "id": "/share/Public",
      "has_child": false
    }
  ]
}
```

---

## 3. Get Total Folder Size (get_total_size)

> Calculated asynchronously, suited to large folders.

### Request
```bash
GET ?func=get_total_size
  &sid=${sid}
  &source_total=${count}
  &source_path=/share/homes/admin
```

### Response (asynchronous)
```json
{
  "status": 1,
  "pid": "66001"
}
```

### Check size calculation progress
```bash
GET ?func=get_total_size_status
  &sid=${sid}
  &pid=${pid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "pid": "66001",
    "status": "finish",        // running / finish
    "total_size": 10737418240, // Bytes (10GB)
    "file_count": 2345,
    "folder_count": 123
  }
}
```

---

## 4. Get the User List (get_user_list)

> List all users on the NAS, used for ACL permission settings.

### Request
```bash
GET ?func=get_user_list
  &sid=${sid}
  &type=${0/1/2}     # 0=local users; 1=local groups; 2=all
  &start=0
  &limit=100
```

### Response
```json
{
  "status": 1,
  "total": 5,
  "datas": [
    {
      "username": "admin",
      "uid": 0,
      "is_admin": 1,
      "user_type": "local"
    },
    {
      "username": "john",
      "uid": 1000,
      "is_admin": 0,
      "user_type": "local"
    }
  ]
}
```

---

## 5. Get the Media Folder List (get_media_folder)

> Returns the media folder paths configured in the media library.

### Request
```bash
GET ?func=get_media_folder
  &sid=${sid}
  &type=${type}    # photo / video / music / all
```

### Response
```json
{
  "status": 1,
  "datas": [
    {
      "path": "/share/homes/admin/Photos",
      "type": "photo",
      "enabled": 1
    }
  ]
}
```

---

## 6. Paginated Listing Example (Python)

```python
def list_all_files(host, sid, dir_path):
    """Get all files in a directory page by page (handles pagination automatically)"""
    base_url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    all_files = []
    start = 0
    limit = 200
    
    while True:
        resp = requests.get(base_url, params={
            'func': 'get_list',
            'sid': sid,
            'is_iso': 0,
            'node': 'share',
            'dir': dir_path,
            'start': start,
            'limit': limit,
            'sort': 'filename',
            'order': 'ASC',
        })
        data = resp.json()
        
        if data.get('status') != 1:
            break
        
        items = data.get('datas', [])
        all_files.extend(items)
        
        total = data.get('total', 0)
        start += limit
        
        if start >= total:
            break
    
    return all_files
```
