---
name: qnap-openlist
description: >
  OpenList file management skill. Operates an OpenList instance deployed on a
  QNAP or an external server through its HTTP API: directory browsing, file
  search, direct links, upload, rename, move, copy, delete, share management
  and search index maintenance. Use when the user mentions an OpenList cloud
  drive, cloud drive management, remote file browsing, or needs to operate on
  network storage content.
---

# OpenList File Management Skill

Calls the OpenList HTTP API through `scripts/openlist.sh`,
providing full file management for an OpenList instance.

---

## Directory Structure

```text
workspace/skills/qnap-openlist/
├── SKILL.md              ← this file (read by the agent at runtime)
├── config.json           ← credentials file (generated automatically after the first login; do not edit by hand)
└── scripts/
    └── openlist.sh       ← core script, the single entry point for all commands
```

---

## Runtime Requirements

- **Shell**: the BusyBox ash built into QTS (`/bin/sh`); no Python needed
- **Tools**: `curl` (built into the system), `jq` (downloaded to `workspace/tools/jq`)
- **A reachable OpenList instance** (local or remote)

---

## Configuration

### Option A — Automatic login (recommended)

On first use, run login once; the credentials are saved to `config.json` automatically:

```bash
sh skills/qnap-openlist/scripts/openlist.sh login \
    --url http://192.168.1.100:5244 \
    --username admin \
    --password yourpassword
```

All later commands no longer need `--url` or `--token`; the script reads `config.json` automatically.

### Option B — Pass parameters every time

Does not rely on the config file; pass them explicitly on every call:

```bash
sh skills/qnap-openlist/scripts/openlist.sh list \
    --url http://192.168.1.100:5244 \
    --token <token> \
    --path /
```

---

## Usage Rules

1. **Read before write**: before any modifying operation (rename, move, copy, remove), use `list` or `get` to confirm the target path exists and is correct.
2. **Never guess paths**: when unsure of a path, `list` and browse level by level first; never run a write operation on a vague path.
3. **remove requires `--path`**: `--names` is a comma-separated list of names, and `--path` specifies the directory they are in.
4. **Do not rush to rebuild the index when a search fails**: troubleshoot in order (see "Search Failure Handling"); `index-build` is the last resort.
5. **Use `--json` when a machine reads the result**: always add `--json` in automated scenarios; omit it for manual browsing.
6. **Do not touch QNAP system directories**: system directories such as `/etc`, `/usr` and `/bin` are not within the OpenList mounts, so there is no need to worry, but still take care not to operate on the NAS shared root directory itself.

---

## Command Reference

How to run: `sh skills/qnap-openlist/scripts/openlist.sh <command> [options]`

### File Operations

| Command    | Function       | Required parameters           |
|:-----------|:---------------|:------------------------------|
| `login`    | Log in and save credentials | `--url --username --password` |
| `list`     | List directory contents   | `--path`                      |
| `dirs`     | List directories only     | `--path`                      |
| `get`      | Get file/directory metadata | `--path`                 |
| `search`   | Search files   | `--keyword`                   |
| `mkdir`    | Create a directory       | `--path`                      |
| `rename`   | Rename         | `--path --new-name`           |
| `move`     | Move a file or directory | `--path --dst`                |
| `recursive-move` | Recursive move (including subdirectories) | `--path --dst`      |
| `copy`     | Copy a file or directory | `--path --dst`                |
| `remove`   | Delete a file or directory | `--names --path`(name list + containing directory)|
| `remove-empty-directory` | Remove empty directories | `--path`         |
| `link`     | Get a direct download link   | `--path`                      |
| `upload`   | Upload a local file   | `--path --file`               |
| `add-offline-download` | Add an offline download task | `--path --urls` |

### Batch Operations

| Command        | Function       | Required parameters                       |
|:---------------|:---------------|:------------------------------------------|
| `batch-rename` | Batch rename     | `--src-dir --rename-pairs`                |
| `regex-rename` | Rename by regex replacement | `--src-dir --src-regex --dst-regex`       |

### Share Management

| Command          | Function     | Required parameters |
|:-----------------|:-------------|:------------|
| `share-list`     | List all shares | None        |
| `share-create`   | Create a share link | `--files`   |
| `share-get`      | Get share details | `--id`      |
| `share-update`   | Update share settings | `--id`      |
| `share-delete`   | Delete a share | `--id`      |

### Index Management

| Command            | Function                     |
|:-------------------|:-----------------------------|
| `index-progress`   | Show current index progress             |
| `index-update`     | Incrementally update the index of specified directories       |
| `index-clear`      | Clear all index data             |
| `index-build`      | Rebuild the full index (slow; use with caution)   |

### Settings Management (administrator)

| Command        | Function     | Required parameters |
|:---------------|:-------------|:----------------|
| `settings-list`| List all settings | None            |
| `settings-get` | Get a single setting | `--key`         |
| `settings-save`| Save a setting | `--key --value` |
| `settings-delete`| Delete a setting | `--key`         |

### Storage Management (administrator)

| Command          | Function     | Required parameters |
|:-----------------|:-------------|:------------------|
| `storage-list`   | List storage mounts | None              |
| `storage-get`    | Get storage details | `--id`            |
| `storage-create` | Create a storage mount | `--driver --mount-path` |
| `storage-update` | Update storage configuration | `--id --config`   |
| `storage-delete` | Delete a storage mount | `--id`            |
| `storage-enable` | Enable a storage | `--id`            |
| `storage-disable`| Disable a storage | `--id`            |
| `storage-load-all`| Reload all storages| None              |

### Driver Information (administrator)

| Command       | Function     |
|:--------------|:-------------|
| `driver-list` | List all drivers |
| `driver-names`| List driver names |

---

## Key Parameter Notes

| Command | Additional parameters | Notes |
|:-----|:---------|:-----|
| `list` | `--page` `--per-page` `--refresh` | `--refresh` forces a refresh of the directory cache |
| `search` | `--path` `--page` `--per-page` `--max-depth` `--no-api` | Uses API search first by default and automatically falls back to directory traversal on failure; `--max-depth` controls the traversal depth (default 6) |
| `move` / `copy` | `--new-name` | Optional, renames at the same time; `--dst` is the destination directory path |
| `remove` | `--names --path` | `--names` is a comma-separated list of names, `--path` is the directory they are in |
| `upload` | `--replace` `--async-upload` | `--replace` overwrites a file with the same name; `--async-upload` uploads as a background task |
| `share-create` | `--files` `--password` `--expire-hours` | `--files` is a comma-separated list of paths; `--expire-hours` sets the validity period (hours) |
| `index-update` | `--paths` | Comma-separated directory paths; if empty, updates everything |
| `index-build` | `--async` | Add `--async` to rebuild asynchronously in the background and avoid request timeouts |
| Global | `--json` `--quiet` | `--json` outputs machine-readable JSON; `--quiet` outputs only the core fields |

---

## Decision Flow

### Directory Browsing

```text
User wants to view the contents of a path
    ↓
list --path <dir> --json
    ↓ if the path is uncertain
list starting from the parent directory, locate level by level
    ↓ only need to confirm whether an object exists
get --path <path>
```

### Search Failure Handling

```text
search --keyword <keyword> returns no results
    ↓ step 1
Change the keyword (shorter, fuzzier, different extension)
    ↓ still no results
list and browse manually level by level to locate it
    ↓ still not found, suspect the index was never built
index-update --paths "/target-dir"   (incremental update, low cost)
    ↓ still no results, and the index is confirmed corrupt or this is the first setup
index-build --async               (last resort)
```

**Do not trigger `index-build` immediately after a search returns no results.**

### Write Operation Flow

```text
Before rename / move / copy / remove:
    ↓
First get --path <path> to confirm the target exists and the path is correct
    ↓
Run the operation
    ↓ after the operation (optional)
list the parent directory to verify the result
```

---

## Output Format

All commands output JSON uniformly:

```json
// Success
{"code": 200, "message": "success", "data": {...}}

// Failure
{"code": 400, "message": "error description", "data": null}
```

Share link format: `http://<host>/@s/<share_id>`. It is provided directly in the `share_link` field of the `share-create` and `share-get` responses; no manual assembly is needed.

---

## Typical Usage Examples

```bash
# List the root directory (JSON output)
sh skills/qnap-openlist/scripts/openlist.sh list --path / --json

# Confirm whether a path exists
sh skills/qnap-openlist/scripts/openlist.sh get --path /Quark/docs

# Search by keyword (API first, automatically falls back to traversal)
sh skills/qnap-openlist/scripts/openlist.sh search --path /Quark --keyword report --json

# Get a direct download link for a file
sh skills/qnap-openlist/scripts/openlist.sh link --path /Quark/video.mp4 --json

# Upload a local file (overwrite same name)
sh skills/qnap-openlist/scripts/openlist.sh upload \
    --path /Backup/ --file /share/Download/report.pdf --replace

# Batch regex rename
sh skills/qnap-openlist/scripts/openlist.sh regex-rename \
    --src-dir /Quark/videos \
    --src-regex "^(.*)\\.MP4$" \
    --dst-regex "\1.mp4"

# Create a password-protected share link (valid for 24 hours)
sh skills/qnap-openlist/scripts/openlist.sh share-create \
    --files /Quark/report.pdf --password abc123 --expire-hours 24 --json

# Incrementally update the index of a specified directory
sh skills/qnap-openlist/scripts/openlist.sh index-update --paths /Quark --json

# Rebuild the full index (asynchronous, suited to large libraries)
sh skills/qnap-openlist/scripts/openlist.sh index-build --async --json
```

---

## Notes

- `config.json` is stored at `skills/qnap-openlist/config.json`. It contains the token in plain text, its permissions are set to 600, and it must not be copied elsewhere.
- The token lifetime is determined by the OpenList server configuration; if a 401 error appears, run `login` again.
- When uploading large files, add `--async-upload` to avoid failures caused by the HTTP request timeout (300 seconds by default).
- `index-build` puts heavy I/O pressure on the OpenList server; use it with caution on low-power QNAP models while the disks are under heavy load.

---

## Custom Error Codes

When the server cannot be reached or a client-side exception occurs, the script returns the following custom error codes:

| Error code | Description | Suggested action |
|:-------|:-----|:---------|
| `997`  | Request timeout | The server responds too slowly or the network is delayed; index operations are already set to 120s; check the server status or add `--async` |
| `998`  | Connection failed | The OpenList instance address is unreachable; check that `--url` is correct, the service is running, and the firewall allows the connection |
| `999`  | Client request error | Malformed parameters (e.g. invalid `--config` JSON) or an unknown Python exception; check the input parameters |

Note: `200` means success; other 3-digit/4-digit error codes are native OpenList server error codes.
