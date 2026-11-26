# File Station Reference 05 — ACL Permission Management

> Base API URL: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`

---

## 1. Get File/Folder ACL Permissions (get_acl_privilege)

### Request
```bash
GET ?func=get_acl_privilege
  &sid=${sid}
  &path=${full_path}
```

### Response
```json
{
  "status": 1,
  "datas": {
    "path": "/share/homes/admin/docs",
    "owner": "admin",
    "group": "administrators",
    "unix_privilege": "rwxr-xr-x",
    "acl_list": [
      {
        "type": "user",             // user / group
        "name": "john",
        "uid": 1000,
        "privilege": {
          "read": 1,
          "write": 0,
          "execute": 1,
          "delete": 0,
          "change_perm": 0
        },
        "inherit": 1                // 1=inherit the parent ACL
      },
      {
        "type": "group",
        "name": "developers",
        "gid": 1001,
        "privilege": {
          "read": 1,
          "write": 1,
          "execute": 1,
          "delete": 1,
          "change_perm": 0
        }
      }
    ]
  }
}
```

---

## 2. Set ACL Permissions (set_acl_privilege)

### Request
```bash
POST ?func=set_acl_privilege
  &sid=${sid}
  &path=${full_path}

POST Body (JSON):
{
  "owner": "admin",
  "group": "administrators",
  "unix_privilege": "rwxr-xr-x",
  "apply_to_children": 1,          // 1=apply recursively to subfolders; 0=current only
  "acl_list": [
    {
      "type": "user",
      "name": "john",
      "privilege": {
        "read": 1,
        "write": 1,
        "execute": 1,
        "delete": 0,
        "change_perm": 0
      },
      "inherit": 1
    }
  ]
}
```

### Response
```json
{ "status": 1 }
```

---

## 3. Get the List of Users/Groups That Can Be Assigned Permissions (get_user_group_list)

> List all users and user groups that can be assigned an ACL.

### Request
```bash
GET ?func=get_user_group_list
  &sid=${sid}
  &path=${full_path}
  &type=${0/1/2/3}    # 0=users only; 1=groups only; 2=users + groups; 3=all (including everyone)
```

### Response
```json
{
  "status": 1,
  "datas": {
    "users": [
      { "name": "admin", "uid": 0, "is_admin": 1 },
      { "name": "john",  "uid": 1000, "is_admin": 0 }
    ],
    "groups": [
      { "name": "administrators", "gid": 0 },
      { "name": "developers",     "gid": 1001 }
    ],
    "special": [
      { "name": "everyone" },
      { "name": "guest" }
    ]
  }
}
```

---

## 4. Set the File Owner (set_owner)

### Request
```bash
GET ?func=set_owner
  &sid=${sid}
  &path=${full_path}
  &owner=${username}
  &group=${group_name}
  &apply_to_children=${0/1}   # 1=recursive
```

### Response
```json
{ "status": 1 }
```

---

## 5. Unix Permission String Reference

```text
rwxrwxrwx
│││││││││└── Others: execute
││││││││└─── Others: write
│││││││└──── Others: read
││││││└───── Group: execute
│││││└────── Group: write
││││└─────── Group: read
│││└──────── Owner: execute
││└───────── Owner: write
│└────────── Owner: read
```

**Common permission values**

| String | Octal | Description |
|--------|--------|------|
| `rwxr-xr-x` | 755 | Standard for directories (owner has full control, others read and execute only) |
| `rw-r--r--` | 644 | Standard for files (owner read/write, others read-only) |
| `rwx------` | 700 | Private directory (owner only) |
| `rwxrwxr-x` | 775 | Group collaboration directory |
| `rw-rw-r--` | 664 | Group collaboration file |

---

## 6. ACL Permission Field Meanings

| Field | Value | Description |
|------|----|------|
| `read` | 0/1 | Read a file / list directory contents |
| `write` | 0/1 | Write/modify/create files |
| `execute` | 0/1 | Execute / enter a directory |
| `delete` | 0/1 | Delete files/subdirectories |
| `change_perm` | 0/1 | Change permissions |
| `inherit` | 0/1 | Whether to inherit from the parent |

---

## 7. Python Permission Management Example

```python
def get_file_permissions(host, sid, path):
    """Get file permissions"""
    resp = requests.get(
        f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi",
        params={'func': 'get_acl_privilege', 'sid': sid, 'path': path}
    )
    return resp.json()

def set_read_only_for_user(host, sid, path, username):
    """Give a user read-only permission on a file/folder"""
    url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    params = {'func': 'set_acl_privilege', 'sid': sid, 'path': path}
    body = {
        "apply_to_children": 0,
        "acl_list": [
            {
                "type": "user",
                "name": username,
                "privilege": {
                    "read": 1,
                    "write": 0,
                    "execute": 1,
                    "delete": 0,
                    "change_perm": 0
                }
            }
        ]
    }
    resp = requests.post(url, params=params, json=body)
    return resp.json()
```
