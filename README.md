# QNAP Agent

> A QNAP QTS-specific AI management assistant based on [PicoClaw](https://github.com/sipeed/picoclaw)
> Installed as a QPKG plugin, deeply adapted to the non-standard Linux environment of QTS 5.x.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: QTS 5.x](https://img.shields.io/badge/Platform-QTS%205.x-green.svg)]()
[![Arch: x86_64 | arm64](https://img.shields.io/badge/Arch-x86__64%20%7C%20arm64-orange.svg)]()

---

> ## ⚠️ Read this carefully before use
>
> This project is in an **early development stage**. The underlying PicoClaw engine explicitly states that it is not recommended for production use before v1.0.
>
> **Before installing, make sure that:**
> - Important data on the NAS has a complete backup **outside this device** (off-site backup or cloud backup)
> - You understand the basics of QNAP QTS and can intervene manually over SSH
> - You understand that AI Agent output should be treated as "suggestions" rather than "reliable instructions", and you stay attentive to every operation
> - It cannot be ruled out that the Agent finds, by repeated probing, restricted commands that get past the security sandbox; all controllability ultimately depends on the Agent's professional conduct
>
> The authors and contributors of this project accept no liability for data loss, system failure, or any other loss caused by using this plugin.
> **Installing it means you have understood and accepted the risks above.**

---

## Table of Contents

- [Why This Exists](#why-this-exists)
- [Features](#features)
- [System Requirements](#system-requirements)
- [Installation](#installation)
- [Configuring an LLM Model](#configuring-an-llm-model)
- [Permission Model](#permission-model)
- [MCP Assistant Integration](#mcp-assistant-integration)
- [OpenList Cloud Drive Management Integration](#openlist-cloud-drive-management-integration)
- [Safe Deletion and the Recycle Bin](#safe-deletion-and-the-recycle-bin)
- [Self-Upgrade Mechanism](#self-upgrade-mechanism)
- [Directory Structure](#directory-structure)
- [Skills Library](#skills-library)
- [FAQ](#faq)
- [Contributing](#contributing)
- [License](#license)

---

## Why This Exists

QNAP QTS is a closed-source system that QNAP has heavily customized on top of the Linux kernel, and it differs markedly from standard Linux: there is no `apt/yum`, no `systemctl`, configuration paths are different, and there are many QNAP-proprietary commands. General-purpose AI knows little about QTS and often gives invalid or even dangerous operating advice.

This project draws on years of my own experience using QNAP NAS devices, from which I gathered some accumulated knowledge; the final code implementation, documentation, and design were handed to an AI Agent. What we do is control the security policy: we require the Agent to run in a non-standard Linux environment like QNAP's in a safer, more stable, and more restrained way, and to follow QNAP NAS-specific commands wherever possible.

I once had a frustrating experience: I assumed that giving the AI high enough system privileges would let it manage the system better. The very first thing the AI did once it had the privileges was run `rm -rf /` to test whether the interception mechanism worked, and the interception code happened to have a broken variable that time -- 7T of data vanished, and the recovery took a week.
It reminded me of Zhang Beihai in *The Three-Body Problem*, whose first act on taking command of the "Natural Selection" was to order: **Full speed ahead (Forward 4)!**

So the core goal of qnap-agent is not to let the AI "do everything", but to let the AI do the right thing within clearly defined boundaries.

---

## Features

| Capability | Description |
|------|------|
| 🧠 QTS-specific knowledge base | Built-in QNAP system knowledge skill packs that understand how QTS differs from standard Linux |
| 📁 File management | File search, organization, batch operations, and permission management for shared folders |
| 🎬 Media management | Video/audio file analysis, media library organization, format identification, and streaming service management |
| 🐳 Docker management | Container deployment, status queries, log analysis, and Compose project management |
| ☁️ OpenList cloud drives | File management across 40+ storage sources, direct link retrieval, share links, offline downloads, and storage mounting |
| 🔍 System diagnostics | QTS log analysis, disk health, memory/CPU monitoring |
| 🔒 Command security sandbox | Regex allow/deny lists intercept dangerous commands to prevent accidental damage to the system |
| 🗑️ Safe deletion tool | `safe-rm.sh` moves files to the `@Recycle` Recycle Bin instead of deleting them permanently |
| 📡 MCP tool integration | Operate the NAS safely through QNAP MCP Assistant without full Shell privileges |
| 💬 Multi-channel access | Web UI (port 18800) / WeChat / QQ Bot / Telegram Bot |
| ⏰ Scheduled heartbeat checks | Automatically checks disk space, container status, and system log anomalies every 30 minutes |
| 🔄 Continuous learning | The Agent automatically organizes new knowledge learned during operations into skill packs and keeps accumulating it |
| ♻️ Self-upgrade mechanism | The watchdog performs binary upgrades and rollbacks automatically, with no manual intervention |

---

## System Requirements

| Item | Requirement |
|------|------|
| QNAP QTS version | ≥ 5.0.0 |
| CPU architecture | x86_64, arm64, armv7 (including arm-x31 / arm-x41) |
| Memory | ≥ 2GB available recommended |
| Storage space | ≥ 200MB (install path) |
| Network | Must be able to reach external LLM APIs |
| Optional dependency | Container Station (required when using the Docker management features) |

---

## Installation

### Manual installation via App Center

1. Download the latest `.qpkg` file from the [Releases page](https://github.com/iranee/qnap-agent/releases)
2. Log in to the QTS web admin interface and open **App Center**
3. Gear icon at the top right → **Install Manually** → upload the `.qpkg` file
4. After installation, click **Open** and visit `http://NAS-IP:18800` in a browser
5. Complete the initial setup:
   - Add at least one LLM model and set it as the default
   - Start the Gateway in the Launcher

---

## Configuring an LLM Model

The config file is at `${QPKG_ROOT}/workspace/config.json`. It is generated from a template at install time; fill in your API Key and you can start using it.

**Recommended LLM providers:**

| Provider | Recommended models | api_base |
|--------|----------|----------|
| Volcano Engine (Doubao) | `doubao-seed-1.6`, `doubao-seed-1.6-flash` | `https://ark.cn-beijing.volces.com/api/v3` |
| Tongyi Qianwen (Alibaba) | `qwen3-max`, `qwen3-plus`, `qwen3-flash` | `https://dashscope.aliyuncs.com/api/v1` |
| DeepSeek | `deepseek-chat`, `deepseek-reasoner` | `https://api.deepseek.com` |
| Moonshot AI Kimi | `kimi-k2.5`, `kimi-k2-thinking` | `https://platform.moonshot.cn/api/v1` |
| Zhipu GLM | `glm-5`, `glm-4.6`, `glm-4-flash` | `https://open.bigmodel.cn/api/paas/v4` |
| ERNIE Bot (Baidu) | `ernie-4.5`, `ernie-3.5`, `ernie-speed` | `https://qianfan.baidubce.com/v2` |
| MiniMax | `MiniMax-M2.7`, `abab6.5s-chat` | `https://api.minimaxi.com/v1` |
| Tencent Hunyuan | `hunyuan-large`, `hunyuan-turbo` | `https://hunyuan.tencentcloudapi.com/v1` |
| OpenAI | `gpt-4o`, `gpt-4o-mini` | `https://api.openai.com/v1` |
| Anthropic Claude (via OpenRouter) | `anthropic/claude-sonnet-4-5` | `https://openrouter.ai/api/v1` |

> For detailed configuration instructions, see the [PicoClaw documentation](https://docs.picoclaw.io/zh-Hans/docs/configuration/)

---

## Permission Model

> ⚠️ **Closed by default: locked on install, unlock as needed**

After installation, the Agent has **no system access** by default:

- ✅ Can access: the `${QPKG_ROOT}/workspace/` working directory (inside the sandbox)
- ❌ Cannot access: `/share/` shared folders and `/etc/config/` system configuration (until authorized)
- ❌ Cannot execute: system package management, firewall changes, user management, disk formatting, firmware upgrades

When you want the Agent to manage a shared folder, you need to **manually add** authorization for the corresponding path in `custom_allow_patterns` in `config.json`. You can also simply **tell the Agent to open up access to that folder**, and the Agent will tell you exactly which configuration needs to be changed.

The reason for this design: **data on a NAS is often irreplaceable, and "open by default" would expose all of your data before you have even figured out what the Agent can do.**

---

## MCP Assistant Integration

QNAP has officially released the [MCP Assistant](https://www.qnap.com/zh-cn/software/mcp-assistant) QPKG, which provides a NAS management interface based on the standard MCP protocol. **QNAP Agent fully integrates the ability to call MCP tools.**

### Why MCP Is Recommended

| Method | Permissions required | Security | Suitable for |
|------|----------|--------|----------|
| **MCP tool calls** | Only a Token; no need to open up the Shell | ✅ High, fine-grained permissions | Everyday queries, file management, user management |
| Direct Shell commands | Requires opening up sandbox paths | ⚠️ Depends on configuration | Docker management, complex scripts |

With MCP, the Agent can complete the vast majority of everyday tasks **without full Shell privileges**, including:

- Querying system status (CPU, memory, disk, temperature, processes)
- Browsing and searching files in shared folders
- Viewing system logs (filterable by level and keyword)
- Managing users and user groups
- Full-text search of file contents (requires Qsirch to be installed)

### Installation and Configuration

1. In the NAS **App Center**, join the Beta program, then search for and install **MCP Assistant**
   > On QTS 5.2.0, download the `.qpkg` manually from the [official website](https://www.qnap.com/zh-cn/software/mcp-assistant) and install it through App Center's manual install.

2. Open MCP Assistant → **Credentials** → **Create** to create a Token
   - **Name**: enter an easily recognizable name, such as `qnap-agent`
   - **Key Type**: choose `Secret Key`
   - **Read-only Mode**:
     - ☑ Checked → read-only permission (recommended for everyday queries, the safest)
     - ☐ Unchecked → full permission (needed for create/delete operations)
   - Click **Create** and note the generated **Token** string

3. Note the Token and the NAS LAN IP, and tell the Agent directly in the chat box:

   ```
   Configure the MCP Assistant connection for me. The NAS IP is 192.168.x.x and the Token is xxxx
   ```

   The Agent will read the built-in QNAP MCP skill document and can use it without restarting the Agent.

> **Security note:** The Token represents full user permissions; do not write it into a code repository or share it publicly. The MCP service uses plain HTTP (port 8442), so use it on the LAN only.

Once configured, just ask the Agent, and state that it should use the QNAP MCP tools for operations from now on:

```
"How much disk space is the NAS using right now?"
"Is there a file called 'invoice' in the Public folder?"
"Have there been any system error logs recently?"
"Which process is using the most CPU right now?"
```

> For detailed tool documentation and calling conventions, see `skills/qnap-mcp/SKILL.md`

---

## OpenList Cloud Drive Management Integration

QNAP Agent fully integrates the ability to call the HTTP API of [OpenList](https://github.com/OpenListTeam/OpenList) (a community fork of AList). Through the built-in `qnap-openlist` skill pack, it provides complete file management for remote cloud drives and cloud drive aggregation sites.

### Why Integrate OpenList

| Method | Suitable for | Advantages |
|------|----------|------|
| **OpenList API calls** | Managing cloud drive aggregation sites and remote cloud drives | ✅ Supports 40+ storage sources (Aliyun Drive, Baidu Netdisk, OneDrive, Google Drive, Quark, etc.) |
| MCP tool calls | Managing QNAP local shared folders | ✅ Fine-grained permissions, no need to open up the Shell |
| Direct Shell commands | Complex scripts, Docker management | ⚠️ Depends on sandbox configuration |

With OpenList, the Agent can manage files uniformly across multiple cloud drives, including:

- Browsing and searching files in all added storages
- Getting direct download links for files (302 redirect or proxied download)
- Uploading, renaming, moving, copying, and deleting files
- Creating share links (with password and expiry settings)
- Managing offline download tasks
- Managing storage mount points and driver configuration
- Building indexes and maintaining search

### Configuration and Usage

On first use, simply tell the Agent about your OpenList instance:

```
Configure the OpenList connection for me. The address is http://192.168.x.x:5244, the username is admin, and the password is xxx
```

The Agent will run the `login` command and save the credentials to `skills/qnap-openlist/openlist-config.json`. No repeated authentication is needed for later operations.

Once configured, you can give cloud drive management instructions to the Agent directly:

```
"Are there any invoice-related files on Aliyun Drive?"
"Copy /Quark/report.pdf to the /Backup/ directory for me"
"Create direct download links for all .jpg files under /Aliyundrive/photos"
"Search all cloud drives for files with the keyword 'contract'"
```

> For the detailed command reference and best practices, see `skills/qnap-openlist/SKILL.md`

---

## Safe Deletion and the Recycle Bin

When performing a delete, the Agent prefers `tools/safe-rm.sh`, which **moves files to the shared folder's `@Recycle` Recycle Bin** instead of deleting them permanently. After deletion, files can be restored through the File Station interface.

**Before using safe deletion, enable the Recycle Bin on your shared folders:**

```
Control Panel → Shared Folders → Edit each shared folder → ☑️ Enable Recycle Bin
```

---

## Self-Upgrade Mechanism

The watchdog (`watchdog.sh`) checks the `update/` directory every 5 minutes:

- Supports two ways of dropping in an upgrade: archives (`.tar.gz`, `.zip`) and plain binary files
- Upgrade package found → verify it is executable → stop the service → back up the old version → replace → restart
- If the upgrade fails, it rolls back to the backup version automatically
- Restarts do not affect conversation memory (the `memory/` directory is fully preserved)

**Automatic update checking is off by default.** You can simply ask the Agent to check for updates:
```
"Check whether there is a new version of qnap-agent for me"
```

## Directory Structure

```
/share/CACHEDEV1_DATA/.qpkg/qnap-agent/
├── qnap-agent.sh          # Service control script (start/stop/restart/status)
├── init-system.sh         # System information collection script (runs automatically at install time)
├── watchdog.sh            # Watchdog (keeps the process alive and handles self-upgrade)
├── config/
│   └── config.json.tpl    # Config file template
├── workspace/             # AI Agent working directory
│   ├── picoclaw           # picoclaw engine binary
│   ├── picoclaw-launcher  # Launcher
│   ├── config.json        # Runtime config (generated from the template at install time)
│   ├── AGENT.md           # Agent behavior guidelines
│   ├── SOUL.md            # Core values
│   ├── TOOLS.md           # Tool definitions
│   ├── IDENTITY.md        # Identity definition
│   ├── USER.md            # User preferences
│   ├── HEARTBEAT.md       # Heartbeat tasks
│   ├── memory/            # Long-term memory (not overwritten on upgrade)
│   │   ├── MEMORY.md      # User memory and operating rules
│   │   └── SYSTEM.md      # NAS system information snapshot
│   ├── state/             # State files
│   ├── sessions/          # Conversation sessions
│   ├── tools/             # Agent tools
│   │   └── safe-rm.sh     # Safe deletion tool (moves to the Recycle Bin)
│   └── skills/            # Skill library
│       ├── qnap-mcp/      # MCP Assistant integration knowledge
│       ├── qnap-skills/   # Core skill index
│       ├── qnap-knowledge/ # Detailed QNAP knowledge base
│       ├── qnap-auth/     # HTTP API authentication (reference only)
│       ├── qnap-filestation/ # File Station API (reference only)
│       └── qnap-openlist/    # OpenList cloud drive API integration
│           ├── SKILL.md      # Command reference and best practices
│           └── scripts/
│               └── openlist.sh # Core script
├── log/                   # Logs
├── run/                   # PID files
└── update/                # Self-upgrade staging
```

---

## Skills Library

Before performing an operation, the Agent consults the skill library first, to make sure it uses the correct commands and safe ways of operating in the non-standard QTS environment.

| Skill | Coverage |
|------|----------|
| `qnap-system` | Differences between QTS and standard Linux, QNAP-proprietary commands, path conventions |
| `qnap-storage` | Storage pools, RAID, logical volumes, disk space analysis |
| `qnap-raid` | RAID troubleshooting, degraded-array recovery, disk replacement procedure |
| `qnap-docker` | Container Station, container management, Compose projects |
| `qnap-media` | Media file analysis, Plex/Emby/Jellyfin, the Arr suite |
| `qnap-network` | Network diagnostics, port queries, Windows 11 SMB compatibility |
| `qnap-security` | Security hardening, emergency handling of Deadbolt ransomware |
| `qnap-backup` | HBS3, snapshot policy, the 3-2-1 backup rule |
| `qnap-ssl` | Let's Encrypt certificate requests, stunnel deployment |
| `qnap-plugins` | Third-party plugins such as ZeroTier, Tailscale, OpenList, NPS |
| `qnap-mcp` | MCP Assistant installation and configuration, full documentation of 24 tools |
| `qnap-openlist` | OpenList cloud drive API integration, file management, sharing, offline downloads, storage management |
| `qnap-forbidden` | List of absolutely forbidden operations, to prevent accidental damage to the system |
| `qnap-learned-*` | Usage experience the Agent accumulates automatically (keeps growing) |

---

## FAQ

**Q: The service won't start after installation?**

Check whether the API Key in `config.json` has been filled in, and look at the log:
```sh
cat /share/CACHEDEV1_DATA/.qpkg/qnap-agent/log/qnap-agent.log
```

**Q: The Agent says it cannot access the /share/ directory?**

This is the normal default security restriction. You need to add the corresponding path to `custom_allow_patterns` in `config.json`, or simply tell the Agent:
```
"Open up access to /share/Public for me"
```

**Q: How can I manage the NAS without giving the Agent Shell privileges?**

Install and configure MCP Assistant, then configure the MCP connection in QNAP Agent. Most everyday queries and file operations can be done through MCP, with no need to open up extra Shell privileges.

**Q: How do I restart the service?**
```sh
/share/CACHEDEV1_DATA/.qpkg/qnap-agent/qnap-agent.sh restart
```

**Q: Will conversation memory be lost after an upgrade?**

No. The `workspace/memory/` directory is fully preserved during upgrades, including the user's nickname, long-term agreements, and what the Agent has learned.
It is recommended to have the Agent back up its memory regularly.

---

## Contributing

Contributions are welcome in the following ways:

- **Submit Skills**: add new skill packs under `skills/qnap-knowledge/`; follow the format of the existing files
- **Report issues**: report bugs or requests through [Issues](https://github.com/iranee/qnap-agent/issues)
- **Improve the docs**: improve the README or the Skills content
- **Test and verify**: test on different NAS models and report compatibility

---
## Community Group
* Group name: Al Agent For QNAP  QQ group number: 1106652839
* Discuss all kinds of QNAP techniques, tips, and problems.
<img src="https://raw.githubusercontent.com/iranee/qnap-agent/refs/heads/main/ai-agent-for-qnap.jpg" alt="QQ GRPUP" width="500"/>

---
![Star History Chart](https://api.star-history.com/svg?repos=iranee/qnap-agent&type=Date)
