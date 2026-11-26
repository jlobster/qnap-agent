# File Station Reference 03 — Network Recycle Bin (Core of Safe Delete)

> ⚠️ **This is the most important reference document for the picoclaw Agent**  
> Deleting files over SSH/command line = permanent loss, unrecoverable  
> Deleting files through the HTTP API (`force=0`) = goes into the Recycle Bin, recoverable  
> This document covers the complete Recycle Bin API operations.

---

## How the Recycle Bin Works

```text
┌─────────────────────────────────────────────────────────────┐
│                  File deletion decision tree                │
│                                                             │
│  picoclaw issues a delete request                           │
│          │                                                  │
│          ▼                                                  │
│   force=0 (default) ──────────────┐                         │
│          │                       │                         │
│          ▼                       │                         │
│   Is the Recycle Bin enabled?    │ force=1                 │
│    ├── Yes → moved to .recycle/ ✅│ ⚠️ Permanent delete, forbidden! │
│    └── No → deleted directly! ⚠️  └──────────────────────   │
│                                                             │
│  Recycle Bin path: the hidden .recycle/ folder in each shared folder │
│  Example: /share/homes/admin/.recycle/                      │
└─────────────────────────────────────────────────────────────┘
```

---

## Prerequisite: Confirm and Enable the Recycle Bin

Before using the Recycle Bin API, you must first enable the "Network Recycle Bin" for each shared folder in the NAS File Station settings.  
You can also query the status through the API (see "Get Recycle Bin status" below).

---

## 1. Get the Recycle Bin File Tree (get_tree + recycle_root)

> List the Recycle Bin contents in all shared folders.

### Request
```bash
GET ?func=get_tree
  &sid=${sid}
  &node=recycle_root          # Fixed value, specifies the Recycle Bin root node
  &is_iso=0
```

### Response
```json
{
  "status": 1,
  "datas": [
    {
      "text": "homes",             // Shared folder name
      "id": "/share/homes",
      "recycle_path": "/share/homes/.recycle",
      "has_child": true,
      "file_count": 12,            // Number of files in the Recycle Bin
      "size": 10485760             // Total bytes used by the Recycle Bin
    },
    {
      "text": "Public",
      "id": "/share/Public",
      "recycle_path": "/share/Public/.recycle",
      "has_child": false,
      "file_count": 0,
      "size": 0
    }
  ]
}
```

---

## 2. Browse Recycle Bin Contents (get_list)

> List the specific files in the Recycle Bin of a shared folder.

### Request
```bash
GET ?func=get_list
  &sid=${sid}
  &is_iso=0
  &node=share
  &dir=/share/homes/.recycle    # Recycle Bin path
  &limit=${items per page, default 100}
  &start=${start offset, default 0}
  &sort=filename                # Sort field: filename/mt/filesize/ftype
  &order=ASC                    # ASC / DESC
```

### Response
```json
{
  "status": 1,
  "total": 5,
  "datas": [
    {
      "filename": "old-document.docx",
      "ftype": "file",
      "filesize": 51200,
      "mt": 1700000000,
      "path": "/share/homes/.recycle/old-document.docx",
      "original_path": "/share/homes/admin/old-document.docx"  // Original location (supported in some versions)
    }
  ]
}
```

---

## 3. Restore Files from the Recycle Bin (recycle_bin_recovery)

> Restore files/folders in the Recycle Bin to a specified location.

### Request
```bash
GET ?func=recycle_bin_recovery
  &sid=${sid}
  &path=${file path in the Recycle Bin}      # Example: /share/homes/.recycle/old-document.docx
  &dest_path=${restore destination path}       # Example: /share/homes/admin (without the file name)
```

### Batch restore (multiple files)
```bash
GET ?func=recycle_bin_recovery
  &sid=${sid}
  &path0=/share/homes/.recycle/file1.txt
  &path1=/share/homes/.recycle/file2.docx
  &total=2
  &dest_path=/share/homes/admin
```

### Response (asynchronous)
```json
{
  "status": 1,
  "pid": "55001"
}
```

### Query restore progress
```bash
GET ?func=get_recycle_bin_recovery_status
  &sid=${sid}
  &pid=${pid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "pid": "55001",
    "progress": 100,
    "total_count": 1,
    "finish_count": 1,
    "status": "finish",      // running / finish / error
    "error_files": []
  }
}
```

---

## 4. Cancel a Restore Operation (cancel_recycle_bin_recovery)

```bash
GET ?func=cancel_recycle_bin_recovery
  &sid=${sid}
  &pid=${pid}
```

**Response**
```json
{ "status": 1 }
```

---

## 5. Clean the Recycle Bin of a Single Shared Folder (clean_recyclebin)

> Empty the Recycle Bin contents of the specified shared folder. This is **unrecoverable** once executed, so use it with caution.

### Request
```bash
GET ?func=clean_recyclebin
  &sid=${sid}
  &path=${shared folder path}          # Example: /share/homes (not the .recycle path)
```

### Response
```json
{
  "status": 1,
  "datas": {
    "cleaned_count": 12,
    "cleaned_size": 10485760
  }
}
```

---

## 6. Empty All Recycle Bins (empty_all_recyclebin)

> Supported in QTS 4.4.1+. Empties the Recycle Bins of all shared folders at once.

### Request
```bash
GET ?func=empty_all_recyclebin
  &sid=${sid}
```

### Response
```json
{
  "status": 1,
  "datas": {
    "total_cleaned_count": 45,
    "total_cleaned_size": 524288000
  }
}
```

---

## 7. Get Recycle Bin Status (get_recyclebin_status)

> Query the Recycle Bin enabled state and usage statistics of each shared folder.

### Request
```bash
GET ?func=get_recyclebin_status
  &sid=${sid}
  &path=${shared folder path}          # Optional, returns all if omitted
```

### Response
```json
{
  "status": 1,
  "datas": [
    {
      "share": "homes",
      "path": "/share/homes",
      "enabled": 1,             // ⚠️ 1=enabled; 0=not enabled (when not enabled, delete = permanent loss)
      "size": 10485760,         // Bytes currently used by the Recycle Bin
      "file_count": 12,
      "auto_clean": 1,          // Whether auto-clean is on (automatically deleted after the set number of days)
      "auto_clean_days": 30     // Number of days for auto-clean
    }
  ]
}
```

---

## 8. Complete picoclaw Safe Delete Implementation

```python
import requests
import time
from xml.etree import ElementTree as ET

class QNAPSafeFileManager:
    """picoclaw safe file manager — ensures delete operations go through the Recycle Bin"""
    
    def __init__(self, host, sid, port=8080):
        self.base_url = f"http://{host}:{port}/cgi-bin/filemanager/utilRequest.cgi"
        self.sid = sid
    
    def _get(self, params):
        params['sid'] = self.sid
        resp = requests.get(self.base_url, params=params)
        return resp.json()
    
    def check_recycle_bin_enabled(self, share_path: str) -> bool:
        """Before deleting, check whether the Recycle Bin is enabled for this shared folder"""
        result = self._get({'func': 'get_recyclebin_status', 'path': share_path})
        if result.get('status') != 1:
            return False
        for share in result.get('datas', []):
            if share.get('enabled') == 1:
                return True
        return False
    
    def safe_delete(self, paths: list, force_if_no_recycle=False) -> dict:
        """
        Safely delete files/folders.
        
        Args:
            paths: list of full paths to delete
            force_if_no_recycle: whether to continue when the Recycle Bin is not enabled (False=refuse to run, True=delete anyway)
        
        Returns:
            {'success': bool, 'pid': str, 'warning': str}
        """
        if not paths:
            return {'success': False, 'error': 'Path list is empty'}
        
        # Check the Recycle Bin status
        share_path = '/' + '/'.join(paths[0].strip('/').split('/')[:2])
        recycle_enabled = self.check_recycle_bin_enabled(share_path)
        
        if not recycle_enabled:
            if not force_if_no_recycle:
                return {
                    'success': False,
                    'error': f'⚠️ Recycle Bin is not enabled for {share_path}, operation aborted. Enable the network Recycle Bin in File Station first.',
                    'recycle_bin_enabled': False
                }
            else:
                warning = f'⚠️ Warning: the Recycle Bin is not enabled for {share_path}, files will be permanently deleted!'
        else:
            warning = None
        
        # Build the delete request (force=0, ensures it goes through the Recycle Bin)
        params = {
            'func': 'delete',
            'total': len(paths),
            'force': 0,          # ⚠️ Always 0
        }
        for i, path in enumerate(paths):
            params[f'path{i}'] = path
        
        result = self._get(params)
        
        if result.get('status') != 1:
            return {'success': False, 'error': result.get('error_code', 'Unknown error')}
        
        pid = result.get('pid')
        return {
            'success': True,
            'pid': pid,
            'warning': warning,
            'recycle_bin_enabled': recycle_enabled,
            'message': f'Files moved to the Recycle Bin (pid={pid})' if recycle_enabled else f'Files deleted (no Recycle Bin protection)',
        }
    
    def wait_for_delete(self, pid: str, timeout=60) -> dict:
        """Wait for the delete task to finish"""
        start = time.time()
        while time.time() - start < timeout:
            result = self._get({'func': 'get_del_status', 'pid': pid})
            if result.get('status') == 1:
                data = result.get('datas', {})
                if data.get('status') == 'finish':
                    return {'done': True, 'error_files': data.get('error_files', [])}
                elif data.get('status') == 'error':
                    return {'done': False, 'error': 'Delete task failed'}
            time.sleep(1)
        return {'done': False, 'error': 'Timed out'}
    
    def recover_from_recycle(self, recycle_path: str, dest_path: str) -> dict:
        """Restore files from the Recycle Bin"""
        result = self._get({
            'func': 'recycle_bin_recovery',
            'path': recycle_path,
            'dest_path': dest_path,
        })
        return result
    
    def list_recycle_bin(self, share_path: str) -> list:
        """List the contents of the Recycle Bin of the specified shared folder"""
        recycle_path = share_path.rstrip('/') + '/.recycle'
        result = self._get({
            'func': 'get_list',
            'is_iso': 0,
            'node': 'share',
            'dir': recycle_path,
        })
        return result.get('datas', [])


# ===================== Usage example =====================

if __name__ == '__main__':
    manager = QNAPSafeFileManager('192.168.1.100', 'my_sid_token')
    
    # ✅ Safe delete (goes through the Recycle Bin)
    result = manager.safe_delete([
        '/share/homes/admin/old-file.txt',
        '/share/homes/admin/temp-dir/',
    ])
    print(result)
    # {'success': True, 'pid': '55002', 'message': 'Files moved to the Recycle Bin (pid=55002)'}
    
    # If the Recycle Bin is not enabled, it is refused outright:
    # {'success': False, 'error': '⚠️ Recycle Bin is not enabled for /share/homes, operation aborted.'}
    
    # Wait for completion
    if result['success']:
        done = manager.wait_for_delete(result['pid'])
        print(done)
    
    # List the Recycle Bin
    items = manager.list_recycle_bin('/share/homes')
    for item in items:
        print(f"  Recycle Bin: {item['filename']} ({item['filesize']} bytes)")
    
    # Restore from the Recycle Bin
    recover_result = manager.recover_from_recycle(
        '/share/homes/.recycle/old-file.txt',
        '/share/homes/admin/restored/'
    )
    print(recover_result)
```

---

## 9. Notes and Best Practices

| Scenario | Recommended practice |
|------|---------|
| picoclaw deletes any file | Always use `force=0` + check the Recycle Bin status |
| Recycle Bin not enabled | Abort the operation and tell the user to first enable it under File Station → Settings → Network Recycle Bin |
| Regular maintenance | You can set auto-clean (30 days) to keep the Recycle Bin from filling the disk |
| Deleting many files | Use batch `path0...pathN`, one request, to reduce the number of API calls |
| Accidental delete via SSH/Terminal | Stop immediately, check the .recycle directory (`ls /share/homes/.recycle/`), and restore with the API |
| Deleting across shared folders | Check the Recycle Bin enabled state separately for each shared folder |
