---
name: qnap-filestation
description: >
  Complete QNAP QTS File Station HTTP API skill pack.
  Covers creating, renaming, copying, moving, and safely deleting (Recycle Bin) files and folders, upload and download,
  ACL permission management, share links, advanced search, media transcoding, DLNA, text editor, storage information, ISO mounting, and all other features.
  This skill pack MUST be used whenever the picoclaw agent needs to perform any file operation on a QNAP NAS.
  This skill pack is based on the official whitepaper QNAP QTS File Station HTTP API v5 (latest version).
  Prerequisite: you must first obtain a sid through the qnap-auth skill pack before making any call.

references:
  - qnap-basic-operations-skill.md       # Create folders, rename, copy, move, delete (including Recycle Bin vs. permanent delete comparison)
  - qnap-upload-download-skill.md        # Upload (standard / chunked resumable), download, thumbnails, compress/extract, file status
  - qnap-recycle-bin-skill.md            # Complete network Recycle Bin operations (core of the agent's safe delete, must read)
  - qnap-file-list-skill.md              # get_tree, get_list, user list, media folders, total size
  - qnap-acl-permissions-skill.md        # ACL permission read/set, user group list, set file owner
  - qnap-share-links-skill.md            # Create/update/delete/list share links, download/upload shares, member management
  - qnap-search-compress-skill.md        # Advanced search conditions, ISO mount/unmount, rotate images
  - qnap-media-dlna-skill.md              # Media library transcoding, DLNA configuration, video format support
  - qnap-storage-info-skill.md           # Storage capacity, hostname, external IP, remote connection
  - qnap-picoclaw-integration-skill.md   # Complete picoclaw integration code, security rules, best practices (must read)
  - qnap-error-codes-skill.md            # Complete File Station API error code reference
---

# QNAP File Station HTTP API — Skill Pack Overview

> Official whitepaper: QNAP QTS File Station HTTP API v5
> Base path for all requests: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`
> Every request must carry the `&sid=${sid}` parameter

---

## Quick API Index

| Operation | func parameter value | Detailed doc |
|------|------------|---------|
| List folder tree | `get_tree` | qnap-file-list-skill.md |
| List files | `get_list` | qnap-file-list-skill.md |
| Create folder | `createdir` | qnap-basic-operations-skill.md |
| Rename | `rename` | qnap-basic-operations-skill.md |
| Copy | `copy` | qnap-basic-operations-skill.md |
| Move | `move` | qnap-basic-operations-skill.md |
| **Safe delete (into Recycle Bin)** | `delete` (force=0) | **qnap-recycle-bin-skill.md ⚠️** |
| Permanent delete (dangerous) | `delete&force=1` | qnap-basic-operations-skill.md |
| Upload file | `upload` | qnap-upload-download-skill.md |
| Chunked upload | `start_chunked_upload` | qnap-upload-download-skill.md |
| Download file | `download` | qnap-upload-download-skill.md |
| Image/video thumbnail | `thumbnail` | qnap-upload-download-skill.md |
| File status/properties | `stat` / `get_property` | qnap-upload-download-skill.md |
| File checksum | `get_checksum` | qnap-upload-download-skill.md |
| Compress files | `compress` | qnap-upload-download-skill.md |
| Extract files | `extract` | qnap-upload-download-skill.md |
| View Recycle Bin | `get_tree&node=recycle_root` | qnap-recycle-bin-skill.md |
| Restore from Recycle Bin | `recycle_bin_recovery` | qnap-recycle-bin-skill.md |
| Empty Recycle Bin (single) | `clean_recyclebin` | qnap-recycle-bin-skill.md |
| Empty all Recycle Bins | `empty_all_recyclebin` | qnap-recycle-bin-skill.md |
| Query Recycle Bin status | `get_recyclebin_status` | qnap-recycle-bin-skill.md |
| View ACL permissions | `getACLPrivilege` | qnap-acl-permissions-skill.md |
| Set ACL permissions | `setACLPrivilege` | qnap-acl-permissions-skill.md |
| Create share link | `create_share_link` | qnap-share-links-skill.md |
| Advanced file search | `search` | qnap-search-compress-skill.md |
| Mount ISO | `mount_iso` | qnap-search-compress-skill.md |
| Unmount ISO | `umount_iso` | qnap-search-compress-skill.md |
| Media library transcoding | `get_transcode_info` | qnap-media-dlna-skill.md |
| Get storage info | `get_storage_info` | qnap-storage-info-skill.md |
| Get hostname | `get_hostname` | qnap-storage-info-skill.md |
| Get external IP | `get_external_ip` | qnap-storage-info-skill.md |

---

## General Request Conventions

```bash
GET http://IP:8080/cgi-bin/filemanager/utilRequest.cgi
  ?func=${function_name}
  &sid=${sid}
  &[other parameters...]
```

### Path format
- Shared folder root path: `/share/ShareName` or `/ShareName`
- Subpath example: `/share/homes/admin/documents/file.txt`
- Recycle Bin path: `/share/ShareName/.recycle/`

### General response structure
```json
{ "status": 1, "func": "createdir", "datas": [] }
```

| status | Meaning |
|--------|------|
| `1` | Success |
| `0` | Failure |

---

## Core Safety Principle for the picoclaw Agent

```text
When deleting files, NEVER use the force=1 parameter!

  func=delete (no force, or force=0) → goes into the network Recycle Bin, recoverable  ✅
  func=delete&force=1               → permanent delete, unrecoverable                  ❌
  SSH rm command                     → equivalent to permanent delete                   ❌

See references/qnap-picoclaw-integration-skill.md for the full implementation
```
---

## Appendix A: Safe Delete Comparison Example

> `safe-rm.sh` is the recommended way to delete. The comparison below shows the difference between deleting via an SSH command line and via the File Station HTTP API, for reference.

```python
# ❌ Old way: SSH command (permanent delete, unrecoverable)
ssh.exec("rm -rf /share/Public/old_file.txt")

# ✅ New way A: use safe-rm.sh (recommended, moves into the @Recycle Recycle Bin)
#   tools/safe-rm.sh /share/Public/old_file.txt

# ✅ New way B: File Station HTTP API (also goes into the Recycle Bin, suited to when API integration is needed)
import requests, base64
from xml.etree import ElementTree as ET

# Step 1: log in to get a sid
resp = requests.get("http://NAS-IP:8080/cgi-bin/authLogin.cgi", params={
    "user": "admin",
    "pwd": base64.b64encode("<YOUR_PASSWORD>".encode()).decode(),
    "client_app": "picoclaw",
})
sid = ET.fromstring(resp.text).findtext("authSid")

# Step 2: safe delete (into the Recycle Bin) — never add force=1
del_resp = requests.get(
    "http://NAS-IP:8080/cgi-bin/filemanager/utilRequest.cgi",
    params={
        "func":  "delete",
        "sid":   sid,
        "path0": "/share/Public/old_file.txt",
        "total": 1,
        "force": 0,   # ← Key! 0 = into the Recycle Bin; 1 = permanent delete (forbidden)
    }
).json()
# Returns: {"status": 1, "pid": "55002"}  → file is in the Recycle Bin, recoverable at any time

# Step 3: if you need to restore from the Recycle Bin
recover_resp = requests.get(
    "http://NAS-IP:8080/cgi-bin/filemanager/utilRequest.cgi",
    params={
        "func":      "recycle_bin_recovery",
        "sid":       sid,
        "path":      "/share/Public/.recycle/old_file.txt",
        "dest_path": "/share/Public/",
    }
).json()
```

---

## Appendix B: Python System Information Query Example

> The code below queries NAS system information through the HTTP API. Replace SID and the NAS IP before use.

```python
import subprocess, re, json

SID    = "your SID"
NAS_IP = "NAS-IP:5000"
COOKIE = f"NAS_SID={SID}"
BASE   = f"https://{NAS_IP}/cgi-bin"

def curl_get(path, params=""):
    url = f"{BASE}/{path}?{params}&sid={SID}" if params else f"{BASE}/{path}?sid={SID}"
    r = subprocess.run(
        ["curl", "-s", "--noproxy", "*", "-k", "-b", COOKIE, url],
        capture_output=True, text=True
    )
    return r.stdout

def xml_val(xml, tag):
    m = re.findall(rf"<{tag}><!\[CDATA\[([^\]]*)\]\]>", xml)
    return m[0].strip() if m else "N/A"

def get_volumes():
    xml = curl_get("disk/disk_manage.cgi", "func=get_volume")
    return [
        {
            "label":    xml_val(row, "vol_label"),
            "used_pct": xml_val(row, "used_percent"),
            "raid":     xml_val(row, "raid_level"),
        }
        for row in re.findall(r"<row>(.*?)</row>", xml, re.DOTALL)
    ]
```
