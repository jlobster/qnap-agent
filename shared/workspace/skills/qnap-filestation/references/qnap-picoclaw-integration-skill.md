# File Station Reference 10 — Complete Safe Integration Guide for the picoclaw Agent

> ⚠️ This is the **authoritative reference** for picoclaw interacting with a QNAP NAS  
> Core principle: **every delete operation must go through the Recycle Bin, never bypass it**

---

## 1. Overall Architecture Design

```text
┌─────────────────────────────────────────────────────────────────┐
│                   picoclaw Agent architecture                   │
│                                                                 │
│  User instruction                                               │
│     │                                                           │
│     ▼                                                           │
│  ┌─────────────────┐                                            │
│  │  QNAPClient     │  ← Single entry point, manages sid lifecycle │
│  │  (auth manager) │                                            │
│  └────────┬────────┘                                            │
│           │                                                     │
│    ┌──────┴──────────────────────────┐                          │
│    │                                │                          │
│    ▼                                ▼                          │
│  ┌──────────────┐         ┌──────────────────┐                  │
│  │  SafeDelete  │         │  FileOperations  │                  │
│  │ (Recycle Bin │         │ (copy/move/search)│                 │
│  │   guard)     │         │                  │                  │
│  └──────────────┘         └──────────────────┘                  │
│                                                                 │
│  HTTP API → QNAP NAS (utilRequest.cgi)                          │
└─────────────────────────────────────────────────────────────────┘
```

---

## 2. Complete Python Client Implementation

```python
#!/usr/bin/env python3
"""
picoclaw QNAP HTTP API client
Safely manages QNAP NAS files through the official HTTP API
"""

import requests
import base64
import time
import os
import json
from xml.etree import ElementTree as ET
from typing import Optional, List, Dict, Any
from dataclasses import dataclass, field


# ─────────────────────────── Data structures ───────────────────────────

@dataclass
class QNAPConfig:
    host: str
    port: int = 8080
    username: str = ""
    password: str = ""
    qtoken: str = ""           # Prefer logging in with qtoken, to avoid sending the password every time
    use_https: bool = False
    verify_ssl: bool = False
    timeout: int = 30


@dataclass
class FileItem:
    filename: str
    ftype: str                 # "file" / "dir"
    path: str
    filesize: int = 0
    mt: int = 0
    privilege: str = ""
    owner: str = ""
    is_shared: int = 0


@dataclass
class DeleteResult:
    success: bool
    pid: Optional[str] = None
    recycle_bin_used: bool = False
    warning: Optional[str] = None
    error: Optional[str] = None


# ─────────────────────────── Auth manager ───────────────────────────

class QNAPAuth:
    """Manages the QNAP authentication session (sid + qtoken)"""
    
    def __init__(self, config: QNAPConfig):
        self.config = config
        self.sid: Optional[str] = None
        self._session = requests.Session()
        if not config.verify_ssl:
            self._session.verify = False
            import urllib3
            urllib3.disable_warnings()
    
    @property
    def base_url(self):
        scheme = "https" if self.config.use_https else "http"
        return f"{scheme}://{self.config.host}:{self.config.port}"
    
    def _encode_password(self, pwd: str) -> str:
        return base64.b64encode(pwd.encode('utf-8')).decode('ascii')
    
    def _parse_auth_xml(self, text: str) -> dict:
        try:
            root = ET.fromstring(text)
            return {
                'auth_passed': root.findtext('authPassed') == '1',
                'sid':         root.findtext('authSid'),
                'qtoken':      root.findtext('qtoken'),
                'is_admin':    root.findtext('isAdmin') == '1',
                'need_2sv':    root.findtext('need_2sv') == '1',
            }
        except ET.ParseError:
            return {'auth_passed': False, 'error': 'XML parsing failed'}
    
    def login(self) -> bool:
        """Automatically choose the best login method"""
        # Prefer qtoken
        if self.config.qtoken:
            ok = self._login_with_qtoken()
            if ok:
                return True
        # Fall back to password login
        return self._login_with_password()
    
    def _login_with_qtoken(self) -> bool:
        resp = self._session.get(
            f"{self.base_url}/cgi-bin/authLogin.cgi",
            params={
                'user':       self.config.username,
                'qtoken':     self.config.qtoken,
                'client_app': 'picoclaw',
            },
            timeout=self.config.timeout
        )
        result = self._parse_auth_xml(resp.text)
        if result['auth_passed']:
            self.sid = result['sid']
            return True
        return False
    
    def _login_with_password(self) -> bool:
        resp = self._session.get(
            f"{self.base_url}/cgi-bin/authLogin.cgi",
            params={
                'user':       self.config.username,
                'pwd':        self._encode_password(self.config.password),
                'remme':      1,        # Get a qtoken, so no password is needed next time
                'client_app': 'picoclaw',
                'client_agent': 'picoclaw/1.0 (NAS-Agent)',
            },
            timeout=self.config.timeout
        )
        result = self._parse_auth_xml(resp.text)
        if result['auth_passed']:
            self.sid = result['sid']
            # Save the qtoken for next time
            if result.get('qtoken'):
                self.config.qtoken = result['qtoken']
            return True
        return False
    
    def logout(self):
        if self.sid:
            try:
                self._session.get(
                    f"{self.base_url}/cgi-bin/authLogout.cgi",
                    params={'sid': self.sid},
                    timeout=10
                )
            except Exception:
                pass
            self.sid = None
    
    def ensure_logged_in(self) -> bool:
        """Make sure the sid is valid; log in again automatically if it is not"""
        if self.sid:
            # Quickly verify that the sid is still valid
            try:
                resp = self._session.get(
                    f"{self.base_url}/cgi-bin/authLogin.cgi",
                    params={'sid': self.sid}, timeout=5
                )
                result = self._parse_auth_xml(resp.text)
                if result['auth_passed']:
                    return True
            except Exception:
                pass
        return self.login()


# ─────────────────────────── Recycle Bin guard ───────────────────────────

class RecycleBinGuard:
    """Guard class that ensures all delete operations go through the Recycle Bin"""
    
    def __init__(self, auth: QNAPAuth):
        self.auth = auth
        self._recycle_status_cache: Dict[str, bool] = {}
        self._cache_ttl = 300    # Cache for 5 minutes
        self._cache_time: Dict[str, float] = {}
    
    def _api(self, params: dict) -> dict:
        params['sid'] = self.auth.sid
        resp = self.auth._session.get(
            f"{self.auth.base_url}/cgi-bin/filemanager/utilRequest.cgi",
            params=params,
            timeout=self.auth.config.timeout
        )
        return resp.json()
    
    def _get_share_path(self, file_path: str) -> str:
        """Extract the shared folder path (e.g. /share/homes) from a full file path"""
        parts = file_path.strip('/').split('/')
        if len(parts) >= 2:
            return '/' + '/'.join(parts[:2])
        return '/' + parts[0]
    
    def is_recycle_bin_enabled(self, share_path: str) -> bool:
        """Check whether the Recycle Bin is enabled for the specified shared folder (cached)"""
        now = time.time()
        if (share_path in self._recycle_status_cache and
                now - self._cache_time.get(share_path, 0) < self._cache_ttl):
            return self._recycle_status_cache[share_path]
        
        result = self._api({'func': 'get_recyclebin_status', 'path': share_path})
        enabled = False
        if result.get('status') == 1:
            for share in result.get('datas', []):
                if share.get('enabled') == 1:
                    enabled = True
                    break
        
        self._recycle_status_cache[share_path] = enabled
        self._cache_time[share_path] = now
        return enabled
    
    def safe_delete(self, paths: List[str], strict=True) -> DeleteResult:
        """
        Safely delete files (forced through the Recycle Bin).
        
        Args:
            paths:  list of file/folder paths to delete
            strict: True=refuse to run if the Recycle Bin is not enabled; False=warn but continue
        
        Returns:
            DeleteResult
        """
        if not paths:
            return DeleteResult(success=False, error="Path list is empty")
        
        # Check the Recycle Bin status of every shared folder involved
        shares_without_recycle = []
        for path in paths:
            share = self._get_share_path(path)
            if not self.is_recycle_bin_enabled(share):
                shares_without_recycle.append(share)
        
        if shares_without_recycle:
            unique = list(set(shares_without_recycle))
            msg = f"The Recycle Bin is not enabled for these shared folders: {', '.join(unique)}"
            if strict:
                return DeleteResult(
                    success=False,
                    error=f"⚠️ Operation aborted. {msg}\n"
                          f"Enable it in File Station → Settings → Network Recycle Bin.",
                    recycle_bin_used=False
                )
            warning = f"⚠️ {msg}, files will be permanently deleted!"
        else:
            warning = None
        
        # Build the delete request (force=0 ensures it goes through the Recycle Bin)
        params = {'func': 'delete', 'total': len(paths), 'force': 0}
        for i, p in enumerate(paths):
            params[f'path{i}'] = p
        
        result = self._api(params)
        
        if result.get('status') != 1:
            return DeleteResult(
                success=False,
                error=f"Delete failed (error_code={result.get('error_code')})"
            )
        
        return DeleteResult(
            success=True,
            pid=result.get('pid'),
            recycle_bin_used=(len(shares_without_recycle) == 0),
            warning=warning
        )
    
    def wait_for_delete(self, pid: str, timeout=120) -> bool:
        """Block and wait for the delete task to finish"""
        start = time.time()
        while time.time() - start < timeout:
            result = self._api({'func': 'get_del_status', 'pid': pid})
            if result.get('status') == 1:
                status = result.get('datas', {}).get('status')
                if status == 'finish':
                    return True
                if status == 'error':
                    return False
            time.sleep(1)
        return False
    
    def list_recycle_bin(self, share_path: str, limit=200) -> List[FileItem]:
        """List the Recycle Bin contents"""
        recycle = share_path.rstrip('/') + '/.recycle'
        result = self._api({
            'func': 'get_list', 'is_iso': 0, 'node': 'share',
            'dir': recycle, 'limit': limit
        })
        items = []
        for d in result.get('datas', []):
            items.append(FileItem(
                filename=d['filename'], ftype=d['ftype'],
                path=d['path'], filesize=d.get('filesize', 0),
                mt=d.get('mt', 0)
            ))
        return items
    
    def recover_file(self, recycle_path: str, dest_path: str) -> dict:
        """Restore a file from the Recycle Bin"""
        return self._api({
            'func': 'recycle_bin_recovery',
            'path': recycle_path,
            'dest_path': dest_path
        })


# ─────────────────────────── Main client ───────────────────────────

class QNAPClient:
    """picoclaw QNAP main client, the unified external interface"""
    
    def __init__(self, config: QNAPConfig):
        self.config = config
        self.auth = QNAPAuth(config)
        self.recycle = RecycleBinGuard(self.auth)
    
    def connect(self) -> bool:
        return self.auth.login()
    
    def disconnect(self):
        self.auth.logout()
    
    def __enter__(self):
        self.connect()
        return self
    
    def __exit__(self, *args):
        self.disconnect()
    
    def _api(self, params: dict) -> dict:
        self.auth.ensure_logged_in()
        params['sid'] = self.auth.sid
        resp = self.auth._session.get(
            f"{self.auth.base_url}/cgi-bin/filemanager/utilRequest.cgi",
            params=params,
            timeout=self.config.timeout
        )
        return resp.json()
    
    # ── File listing ──────────────────────────────────────
    
    def list_dir(self, path: str, start=0, limit=200,
                 sort='filename', order='ASC') -> dict:
        """List directory contents"""
        return self._api({
            'func': 'get_list', 'is_iso': 0, 'node': 'share',
            'dir': path, 'start': start, 'limit': limit,
            'sort': sort, 'order': order
        })
    
    def list_all(self, path: str) -> List[FileItem]:
        """Get all files in a directory with pagination"""
        all_items = []
        start = 0
        limit = 200
        while True:
            result = self.list_dir(path, start=start, limit=limit)
            if result.get('status') != 1:
                break
            items = result.get('datas', [])
            for d in items:
                all_items.append(FileItem(**{
                    k: d[k] for k in
                    ['filename', 'ftype', 'path', 'filesize', 'mt', 'privilege', 'owner', 'is_shared']
                    if k in d
                }))
            total = result.get('total', 0)
            start += limit
            if start >= total:
                break
        return all_items
    
    def stat(self, path: str) -> dict:
        """Get file/folder properties"""
        return self._api({'func': 'stat', 'path': path})
    
    # ── File operations ──────────────────────────────────────
    
    def create_dir(self, parent_path: str, name: str) -> dict:
        return self._api({'func': 'createdir', 'dest_path': parent_path, 'dest_folder': name})
    
    def rename(self, path: str, new_name: str) -> dict:
        return self._api({'func': 'rename', 'path': path, 'newname': new_name})
    
    def copy(self, sources: List[str], dest: str, mode=2) -> dict:
        """Copy files/folders. mode: 0=skip, 1=overwrite, 2=auto-rename"""
        params = {'func': 'copy', 'source_total': len(sources), 'dest_path': dest, 'mode': mode}
        for i, s in enumerate(sources):
            params['source_path' if i == 0 else f'source_path{i}'] = s
        return self._api(params)
    
    def move(self, sources: List[str], dest: str, mode=2) -> dict:
        """Move files/folders"""
        params = {'func': 'move', 'source_total': len(sources), 'dest_path': dest, 'mode': mode}
        for i, s in enumerate(sources):
            params['source_path' if i == 0 else f'source_path{i}'] = s
        return self._api(params)
    
    # ── Safe delete (core feature) ──────────────────────────
    
    def delete(self, paths: List[str], strict=True) -> DeleteResult:
        """
        ⚠️ picoclaw's only delete entry point — forces use of the Recycle Bin
        
        strict=True (default): refuse to delete when the Recycle Bin is not enabled
        strict=False:          warn but continue when the Recycle Bin is not enabled (permanent delete)
        """
        self.auth.ensure_logged_in()
        result = self.recycle.safe_delete(paths, strict=strict)
        if result.success and result.pid:
            self.recycle.wait_for_delete(result.pid)
        return result
    
    def list_recycle(self, share_path: str) -> List[FileItem]:
        """List the Recycle Bin contents"""
        return self.recycle.list_recycle_bin(share_path)
    
    def recover(self, recycle_path: str, dest_path: str) -> dict:
        """Restore a file from the Recycle Bin"""
        return self.recycle.recover_file(recycle_path, dest_path)
    
    # ── Search ──────────────────────────────────────────
    
    def search(self, root: str, pattern: str, file_type=0) -> List[FileItem]:
        """Search for files; returns the results after completion"""
        self.auth.ensure_logged_in()
        start_resp = self._api({
            'func': 'search', 'source_path': root,
            'pattern': pattern, 'file_type': file_type,
            'recursive': 1, 'limit': 500
        })
        pid = start_resp.get('pid')
        if not pid:
            return []
        
        for _ in range(60):
            time.sleep(1)
            result = self._api({'func': 'get_search_status', 'pid': pid, 'limit': 500})
            if result.get('datas', {}).get('status') == 'finish':
                return [
                    FileItem(filename=d['filename'], ftype=d['ftype'],
                             path=d['path'], filesize=d.get('filesize', 0))
                    for d in result.get('datas', {}).get('results', [])
                ]
        return []
    
    # ── Storage information ──────────────────────────────────
    
    def storage_info(self) -> List[dict]:
        result = self._api({'func': 'get_storage_info'})
        return result.get('datas', [])
    
    def check_disk_warning(self, threshold=85) -> List[str]:
        """Return the list of storage volume names whose usage exceeds the threshold"""
        warnings = []
        for vol in self.storage_info():
            if vol['total'] > 0:
                pct = vol['used'] / vol['total'] * 100
                if pct >= threshold:
                    warnings.append(f"{vol['share']}: {pct:.1f}%")
        return warnings
    
    # ── Text files ──────────────────────────────────────
    
    def read_text(self, path: str, start_line=1, line_count=200) -> str:
        result = self._api({
            'func': 'read_text_file', 'path': path,
            'start_line': start_line, 'line_count': line_count
        })
        return result.get('datas', {}).get('content', '')
    
    def write_text(self, path: str, content: str, mode='write') -> bool:
        self.auth.ensure_logged_in()
        resp = self.auth._session.post(
            f"{self.auth.base_url}/cgi-bin/filemanager/utilRequest.cgi",
            params={'func': 'write_text_file', 'sid': self.auth.sid, 'path': path},
            data={'content': content, 'mode': mode},
            timeout=self.config.timeout
        )
        return resp.json().get('status') == 1


# ─────────────────────────── Usage example ───────────────────────────

if __name__ == '__main__':
    
    # Initialize the config (reading sensitive information from environment variables is recommended)
    config = QNAPConfig(
        host=os.environ.get('QNAP_HOST', '192.168.1.100'),
        username=os.environ.get('QNAP_USER', 'admin'),
        password=os.environ.get('QNAP_PASS', ''),
        qtoken=os.environ.get('QNAP_QTOKEN', ''),   # Used first when a qtoken is available
    )
    
    # Use a with statement to ensure automatic logout
    with QNAPClient(config) as client:
        
        # ✅ 1. Safe delete (automatically checks the Recycle Bin status)
        print("=== Safe delete demo ===")
        result = client.delete([
            '/share/homes/admin/temp-file.txt',
            '/share/homes/admin/old-dir/',
        ])
        if result.success:
            print(f"✅ Delete succeeded, Recycle Bin protection: {result.recycle_bin_used}")
        else:
            print(f"❌ Delete failed: {result.error}")
        
        # ✅ 2. List the Recycle Bin contents
        print("\n=== Recycle Bin contents ===")
        items = client.list_recycle('/share/homes')
        for item in items:
            print(f"  📁 {item.filename} ({item.filesize} bytes)")
        
        # ✅ 3. Restore from the Recycle Bin
        if items:
            recover_result = client.recover(
                items[0].path,
                '/share/homes/admin/recovered/'
            )
            print(f"\nRestore result: {recover_result}")
        
        # ✅ 4. Search files
        print("\n=== Search PDF files ===")
        results = client.search('/share/homes', '*.pdf', file_type=1)
        for r in results[:5]:
            print(f"  📄 {r.path}")
        
        # ✅ 5. Disk usage warning
        print("\n=== Disk usage warning ===")
        warnings = client.check_disk_warning(threshold=80)
        if warnings:
            for w in warnings:
                print(f"  ⚠️ {w}")
        else:
            print("  ✅ Usage of all storage volumes is normal")
```

---

## 3. Environment Variable Configuration (Recommended)

```bash
# ~/.env or docker-compose.yml
QNAP_HOST=192.168.1.100
QNAP_PORT=8080
QNAP_USER=admin
QNAP_PASS=<YOUR_PASSWORD>          # Can be removed after the first login, use qtoken instead
QNAP_QTOKEN=                     # Filled in automatically after the first login

# Security policy
QNAP_STRICT_DELETE=true          # true=refuse to delete when the Recycle Bin is not enabled
QNAP_RECYCLE_CHECK_INTERVAL=300  # Recycle Bin status cache time (seconds)
```

---

## 4. picoclaw Tool Function Registration (LangChain/Claude Tools Style)

```python
# Register QNAP operations as tools the agent can call

QNAP_TOOLS = [
    {
        "name": "qnap_list_files",
        "description": "List the files and folders in a specified directory on the QNAP NAS",
        "parameters": {
            "path": {"type": "string", "description": "Full path of the directory, e.g. /share/homes/admin"},
            "limit": {"type": "integer", "description": "Maximum number of entries to return, default 100"},
        },
    },
    {
        "name": "qnap_safe_delete",
        "description": "Safely delete files/folders on the QNAP NAS (through the Recycle Bin, recoverable). Note: never use permanent delete.",
        "parameters": {
            "paths": {"type": "array", "items": {"type": "string"}, "description": "List of full paths to delete"},
        },
    },
    {
        "name": "qnap_recover_file",
        "description": "Restore a file from the QNAP Recycle Bin to a specified location",
        "parameters": {
            "recycle_path": {"type": "string", "description": "Path of the file in the Recycle Bin"},
            "dest_path": {"type": "string", "description": "Destination directory to restore to"},
        },
    },
    {
        "name": "qnap_copy_file",
        "description": "Copy files/folders on the QNAP to another location",
        "parameters": {
            "sources": {"type": "array", "items": {"type": "string"}, "description": "List of source paths"},
            "dest": {"type": "string", "description": "Destination directory path"},
        },
    },
    {
        "name": "qnap_move_file",
        "description": "Move files/folders on the QNAP to another location",
        "parameters": {
            "sources": {"type": "array", "items": {"type": "string"}, "description": "List of source paths"},
            "dest": {"type": "string", "description": "Destination directory path"},
        },
    },
    {
        "name": "qnap_search_files",
        "description": "Search for files on the QNAP NAS (supports the * wildcard)",
        "parameters": {
            "root": {"type": "string", "description": "Search starting path"},
            "pattern": {"type": "string", "description": "File name keyword or wildcard, e.g. *.pdf"},
        },
    },
    {
        "name": "qnap_list_recycle",
        "description": "List the files in the QNAP Recycle Bin (view deleted files that can be restored)",
        "parameters": {
            "share_path": {"type": "string", "description": "Shared folder path, e.g. /share/homes"},
        },
    },
    {
        "name": "qnap_disk_status",
        "description": "Check the disk usage and remaining space of each storage volume on the QNAP NAS",
        "parameters": {},
    },
]
```

---

## 5. Common Problems and Notes

| Problem | Cause | Solution |
|------|------|---------|
| Delete returns success but the file is gone | Recycle Bin not enabled | Enable it in File Station → Settings → Network Recycle Bin |
| sid expired (401/unauthorized) | A sid has a lifecycle | Use `ensure_logged_in()` to log in again automatically |
| Garbled Chinese file names | URL encoding issue | requests handles this automatically, but avoid building URLs by hand |
| Large file upload times out | Default timeout is too short | Use chunked upload, or increase the timeout setting |
| qtoken invalid | NAS restarted or manually logged out | Catch the authentication failure and log in again with the password to get a new qtoken |
| HTTPS certificate error | Self-signed certificate | Set `verify_ssl=False` (internal network use only) |
| Recycle Bin is full | Not cleaned for a long time | Call `clean_recyclebin` periodically or set the auto-clean days |
