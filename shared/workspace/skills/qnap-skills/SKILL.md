---
name: qnap-skills
description: "Master directory of QNAP skill packages. Contains the complete index of all QNAP-related skills: the system knowledge base (qnap-knowledge), HTTP API authentication (qnap-auth), and the File Station API (qnap-filestation)."
---

# Master Directory of QNAP Skill Packages

> This file is the main index of all QNAP-related skills.
> Even if this file is removed from the Agent's skill list, the actual skill files remain in their corresponding directories.
> A condensed version of the index is embedded in AGENT.md, to ensure the skills are always available.

---

## Skill Category Overview

### 1. QNAP System Knowledge Base (qnap-knowledge)

> Pure knowledge skills, with no HTTP API calls involved. Applicable to all Agents performing system operations in the QNAP QTS environment.

| Skill file | Description |
|---|---|
| `skills/qnap-knowledge/Readme.md` | Knowledge base entry index |
| `skills/qnap-knowledge/qnap-system-skill.md` | QTS system architecture, command differences, QPKG management |
| `skills/qnap-knowledge/qnap-quirks-skill.md` | RAM disk pitfalls, settings lost after reboot, crontab persistence |
| `skills/qnap-knowledge/qnap-storage-skill.md` | Storage architecture, space analysis, shared folders |
| `skills/qnap-knowledge/qnap-raid-skill.md` | RAID status, degraded-state recovery, disk replacement |
| `skills/qnap-knowledge/qnap-snapshot-recovery-skill.md` | Hands-on snapshot recovery, read-only storage pool repair, cross-storage-pool migration |
| `skills/qnap-knowledge/qnap-network-skill.md` | Network configuration, SMB/NFS, remote access |
| `skills/qnap-knowledge/qnap-docker-skill.md` | Docker, Container Station, Compose |
| `skills/qnap-knowledge/qnap-media-skill.md` | ffmpeg, media file analysis, media services |
| `skills/qnap-knowledge/qnap-application-skill.md` | QuMagie, Video Station, QVR, virtualization |
| `skills/qnap-knowledge/qnap-backup-skill.md` | HBS3, snapshots, the 3-2-1 backup strategy |
| `skills/qnap-knowledge/qnap-security-skill.md` | Security hardening, ransomware emergency response |
| `skills/qnap-knowledge/qnap-performance-skill.md` | SMB performance tuning, iSCSI, Qtier |
| `skills/qnap-knowledge/qnap-firmware-skill.md` | Firmware upgrades, version management |
| `skills/qnap-knowledge/qnap-ssl-skill.md` | QTS SSL/TLS certificate generation and management guide |
| `skills/qnap-knowledge/qnap-plugins-skill.md` | ZeroTier, OpenList, NPS, GoCron |
| `skills/qnap-knowledge/qnap-forbidden-skill.md` | Prohibited operations and safety red lines |
| `skills/qnap-knowledge/qnap-cli-reference-skill.md` | Command quick reference |
| `skills/qnap-knowledge/qnap-shares-skill.md` | Shared folders, SMB, NFS, FTP |
| `skills/qnap-knowledge/qnap-qnap-entware.md` | Entware package manager |
| `skills/qnap-knowledge/qnap-troubleshooting-skill.md` | Common fault diagnosis and troubleshooting |
| `skills/qnap-knowledge/qnap-learning-skill.md` | Rules for capturing and organizing new knowledge |

---

### 2. QNAP HTTP API Authentication (qnap-auth)

> An HTTP API skill that interacts with the QNAP NAS through the network API. You must first obtain an sid session token.

| Skill file | Description |
|---|---|
| `skills/qnap-auth/SKILL.md` | QTS HTTP API authentication (password/qtoken/2SV login, sid management) |

**Source:** QNAP official whitepaper QTS HTTP API – Authentication v5.1.0

**Important note (password encoding):**
```python
# Correct: UTF-16-LE, then Base64
base64.b64encode(password.encode('utf-16-le'))
# Wrong (fails for non-ASCII passwords):
base64.b64encode(password.encode('utf-8'))
```

---

### 3. QNAP File Station API (qnap-filestation)

> An HTTP API skill that operates on files on the QNAP through the File Station HTTP API. Prerequisite: qnap-auth.

| Skill file | Description |
|---|---|
| `skills/qnap-filestation/SKILL.md` | File Station API overview and quick index |
| `skills/qnap-filestation/references/qnap-basic-operations-skill.md` | Create/rename/copy/move/delete |
| `skills/qnap-filestation/references/qnap-upload-download-skill.md` | Upload/download/resumable transfer/thumbnails |
| `skills/qnap-filestation/references/qnap-recycle-bin-skill.md` | Safe delete, Recycle Bin recovery (⚠️ core safety mechanism) |
| `skills/qnap-filestation/references/qnap-file-list-skill.md` | File tree/listing/search |
| `skills/qnap-filestation/references/qnap-acl-permissions-skill.md` | Reading and setting permissions |
| `skills/qnap-filestation/references/qnap-share-links-skill.md` | Creating and managing share links |
| `skills/qnap-filestation/references/qnap-search-compress-skill.md` | Search/ISO mounting/compression and extraction |
| `skills/qnap-filestation/references/qnap-media-dlna-skill.md` | Media transcoding, DLNA |
| `skills/qnap-filestation/references/qnap-storage-info-skill.md` | Storage capacity, hostname |
| `skills/qnap-filestation/references/qnap-picoclaw-integration-skill.md` | Best practices for Agent integration |
| `skills/qnap-filestation/references/qnap-error-codes-skill.md` | Complete reference of File Station error codes |

**Source:** QNAP official whitepaper QNAP QTS File Station HTTP API v5

---

## Skill Invocation Principles

1. **Read SOUL.md first** — confirm the behavioral boundaries before any operation
2. **Use the knowledge base for system operations** — when no HTTP API is needed, refer directly to qnap-knowledge
3. **Use the File Station API for file operations** — when you need to operate on files, authenticate first (qnap-auth), then call (qnap-filestation)
4. **The two skill sets are independent** — qnap-knowledge and the API skills are not mixed with each other
5. **WEB UI first** — see the first principle in SOUL.md

---

## Quick Decision Tree

```text
What is the user's task?
  ├── System information/status query → qnap-knowledge/qnap-system-skill.md
  ├── Storage/RAID query → qnap-knowledge/qnap-storage-skill.md + qnap-raid-skill.md
  ├── Network problem → qnap-knowledge/qnap-network-skill.md
  ├── Docker containers → qnap-knowledge/qnap-docker-skill.md
  ├── Backup/snapshots → qnap-knowledge/qnap-backup-skill.md
  │                (read-only status queries; for creating tasks, guide the user to the GUI)
  ├── File operations (via the HTTP API)
  │   ├── Log in to get an sid → qnap-auth/SKILL.md
  │   └── File operations → qnap-filestation/SKILL.md + references/
  ├── Troubleshooting → qnap-knowledge/qnap-troubleshooting-skill.md
  └── Unsure whether an operation is allowed → qnap-knowledge/qnap-forbidden-skill.md + SOUL.md
```
