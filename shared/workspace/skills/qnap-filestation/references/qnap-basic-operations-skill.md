# QNAP File Station API — Basic File Operations

> Base path: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`
> Every request must include `&sid=${sid}`

---

## 1. Create a Folder (createdir)

### Request
```bash
GET .../utilRequest.cgi
  ?func=createdir
  &sid=${sid}
  &dest_path=${parent_path}     # Parent directory path, e.g. /Public
  &dest_folder=${folder_name}   # Name of the folder to create
```

### Parameters

| Parameter | Required | Description |
|------|------|------|
| `dest_path` | Yes | Parent directory path, e.g. `/Public` or `/homes/admin` |
| `dest_folder` | Yes | New folder name |

### Response
```json
{
  "status": 1,
  "func": "createdir",
  "path": "/Public/New Folder"
}
```

**status values**

| Value | Description |
|----|------|
| `1` | Created successfully |
| `0` | Failed (insufficient permissions or path does not exist) |
| `2` | Folder already exists |

---

## 2. Rename (rename)

### Request
```bash
GET .../utilRequest.cgi
  ?func=rename
  &sid=${sid}
  &path=${file_or_folder_path}   # Full path of the item to rename
  &newname=${new_name}           # New name (without path)
```

### Parameters

| Parameter | Required | Description |
|------|------|------|
| `path` | Yes | Full path of the target file or folder, e.g. `/Public/old_name.txt` |
| `newname` | Yes | New name, e.g. `new_name.txt` |

### Response
```json
{
  "status": 1,
  "func": "rename"
}
```

**status values**

| Value | Description |
|----|------|
| `1` | Renamed successfully |
| `2` | New name already exists |
| `4` | No permission |
| `5` | Name contains illegal characters |

---

## 3. Copy Files/Folders (copy)

### Request
```bash
GET .../utilRequest.cgi
  ?func=copy
  &sid=${sid}
  &path=${src_path}              # Source path (multiple allowed, comma-separated)
  &dest_path=${dest_path}        # Destination directory path
  &overwrite=${0/1}              # 1=overwrite files with the same name
```

### Batch copy (multiple sources)
```bash
# Pass multiple file paths as path[]=xxx (POST form) or comma-separated
POST .../utilRequest.cgi
Body: func=copy&sid=${sid}&path[]=../file1.txt&path[]=/Public/file2.txt&dest_path=/Backup&overwrite=0
```

### Parameters

| Parameter | Required | Description |
|------|------|------|
| `path` | Yes | Source file or folder path; for multiple, use the array form `path[]=...` |
| `dest_path` | Yes | Destination directory path |
| `overwrite` | No | `1`=overwrite files with the same name; `0`=do not overwrite (default) |

### Response
```json
{
  "status": 1,
  "func": "copy",
  "pid": "12345"
}
```

> `pid` is the background task ID; check progress with `func=get_copy_status&pid=12345`

### Check copy progress
```bash
GET .../utilRequest.cgi
  ?func=get_copy_status
  &sid=${sid}
  &pid=${pid}
```

**Response**
```json
{
  "status": 1,
  "func": "get_copy_status",
  "datas": {
    "percent": 75,
    "total": 100,
    "current_file": "/Public/file.txt",
    "is_finished": 0
  }
}
```

---

## 4. Move Files/Folders (move)

### Request
```bash
GET .../utilRequest.cgi
  ?func=move
  &sid=${sid}
  &path=${src_path}              # Source path
  &dest_path=${dest_path}        # Destination directory path
  &overwrite=${0/1}
```

### Parameters

| Parameter | Required | Description |
|------|------|------|
| `path` | Yes | Source file or folder path; for multiple, use `path[]=` |
| `dest_path` | Yes | Destination directory path |
| `overwrite` | No | `1`=overwrite files with the same name; `0`=do not overwrite (default) |

### Response
```json
{
  "status": 1,
  "func": "move",
  "pid": "12346"
}
```

---

## 5. Delete Files/Folders (delete)

> ⚠️ **The most important operation! Always distinguish between the two delete modes!**

### 5.1 Safe delete — moves to the Recycle Bin (recommended for picoclaw)

```bash
GET .../utilRequest.cgi
  ?func=delete
  &sid=${sid}
  &path=${path}                  # Path to delete (use path[]= for multiple)
```

**If you omit the `force` parameter or set `force=0`, the files go to the network Recycle Bin and can be restored.**

### 5.2 Permanent delete — not recoverable (picoclaw is forbidden from using this)

```bash
GET .../utilRequest.cgi
  ?func=delete
  &sid=${sid}
  &path=${path}
  &force=1                       # ← This parameter bypasses the Recycle Bin! Permanent delete!
```

### Parameters

| Parameter | Required | Description |
|------|------|------|
| `path` | Yes | Path of the file or folder to delete; for multiple, use `path[]=` |
| `force` | No | `1`=permanent delete (bypasses the Recycle Bin); `0` or omitted=move to the Recycle Bin |

### Response
```json
{
  "status": 1,
  "func": "delete",
  "pid": "12347"
}
```

### Check delete progress
```bash
GET .../utilRequest.cgi
  ?func=get_del_status
  &sid=${sid}
  &pid=${pid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "percent": 100,
    "is_finished": 1,
    "total": 3,
    "current_file": "/Public/file3.txt"
  }
}
```

---

## 6. Open/Get a File Viewer (open_file / get_viewer)

### open_file
```bash
GET .../utilRequest.cgi
  ?func=open_file
  &sid=${sid}
  &path=${file_path}
```

Returns the viewer URL suited to the file.

### get_viewer
```bash
GET .../utilRequest.cgi
  ?func=get_viewer
  &sid=${sid}
  &path=${file_path}
  &type=${viewer_type}
```

**viewer_type options**

| Value | Description |
|----|------|
| `photo` | Photo viewer |
| `video` | Video player |
| `music` | Music player |
| `doc` | Document viewer |

---

## 7. Python Example Code

```python
import requests

class QNAPFileOps:
    def __init__(self, host, sid, port=8080):
        self.base_url = f"http://{host}:{port}/cgi-bin/filemanager/utilRequest.cgi"
        self.sid = sid
    
    def _get(self, params: dict) -> dict:
        params['sid'] = self.sid
        resp = requests.get(self.base_url, params=params)
        return resp.json()
    
    def create_dir(self, parent_path: str, folder_name: str) -> dict:
        """Create a folder"""
        return self._get({'func': 'createdir', 'dest_path': parent_path, 'dest_folder': folder_name})
    
    def rename(self, path: str, new_name: str) -> dict:
        """Rename a file or folder"""
        return self._get({'func': 'rename', 'path': path, 'newname': new_name})
    
    def copy(self, src_paths: list, dest_path: str, overwrite=False) -> dict:
        """Copy files/folders to the destination directory"""
        params = {'func': 'copy', 'dest_path': dest_path, 'overwrite': 1 if overwrite else 0}
        resp = requests.get(self.base_url, params={**params, 'sid': self.sid,
                            **{f'path[{i}]': p for i, p in enumerate(src_paths)}})
        return resp.json()
    
    def move(self, src_paths: list, dest_path: str, overwrite=False) -> dict:
        """Move files/folders to the destination directory"""
        params = {'func': 'move', 'dest_path': dest_path, 'overwrite': 1 if overwrite else 0}
        resp = requests.get(self.base_url, params={**params, 'sid': self.sid,
                            **{f'path[{i}]': p for i, p in enumerate(src_paths)}})
        return resp.json()
    
    def safe_delete(self, paths: list) -> dict:
        """Safe delete: files go to the Recycle Bin (recommended)"""
        # Note: never add the force=1 parameter!
        params = {'func': 'delete'}
        resp = requests.get(self.base_url, params={**params, 'sid': self.sid,
                            **{f'path[{i}]': p for i, p in enumerate(paths)}})
        return resp.json()
    
    def permanent_delete(self, paths: list) -> dict:
        """Permanent delete: not recoverable! Use only when explicitly required"""
        params = {'func': 'delete', 'force': 1}
        resp = requests.get(self.base_url, params={**params, 'sid': self.sid,
                            **{f'path[{i}]': p for i, p in enumerate(paths)}})
        return resp.json()
    
    def get_delete_status(self, pid: str) -> dict:
        """Check the progress of a delete task"""
        return self._get({'func': 'get_del_status', 'pid': pid})
```
