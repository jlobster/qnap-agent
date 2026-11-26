# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repository is

A fork of [iranee/qnap-agent](https://github.com/iranee/qnap-agent) (origin: `jlobster/qnap-agent`). Its purpose is to be an **English translation of the upstream project**: the README, the agent's workspace documents, the skills, the user-facing log and error strings in the scripts, and the CI messages. Upstream is written in Chinese. Every text file in this fork has been translated (2026-11-26, from upstream commit `97050a6`), with one deliberate exception: `shared/workspace/SOUL.md` keeps the Chinese delete-trigger words (`清空`, `删除`, `不要了`, `清理`), because the agent must still recognise them when a user types them. `ai-agent-for-qnap.jpg` (upstream's QQ-group image) contains Chinese text that can't be translated in place.

The translation goals:

- **Keep behaviour identical to upstream.** Translate prose, comments, and strings. Do not refactor, rename files or directories, or change logic as part of a translation. Keeping the structure the same is what lets upstream changes be merged into this fork.
- **Leave machine-read values alone.** Skill `name:` slugs, file and directory names, config keys, regexes, command names, and paths are identifiers, not text.
- Upstream pushes new commits regularly (PicoClaw version bumps, skill knowledge updates). To bring them in, add upstream as a remote (`git remote add upstream https://github.com/iranee/qnap-agent.git`), merge, and then translate the files that changed.
- Preserve each file's line endings. Some files are committed with CRLF, a few with mixed endings, and the rest with LF (check with `git ls-files --eol`). A rewrite that changes them turns a translation into a whole-file diff.
- In YAML frontmatter, an English `description:` must not contain `: ` unless it is quoted. Chinese text used a full-width colon, so a literal translation can break the YAML.
- Upstream-specific references (the issues URL, the QQ group, the star-history badge, `QPKG_AUTHOR`'s link) point at iranee's project. Ask the user before repointing any of them at this fork.

## What the product is

QAgent is a QNAP QTS 5.x **QPKG** (App Center package). It wraps the [PicoClaw](https://github.com/sipeed/picoclaw) AI-agent engine and adds a QTS-specific knowledge base and a command sandbox. Once installed, it serves a web UI on port **18800**. The repository holds no engine source: the `picoclaw` and `picoclaw-launcher` binaries are downloaded at build time.

## Build and checks

There is no local build, test suite, or linter. Packages are built only by the GitHub Actions workflow `.github/workflows/Build_QNAP-AGENT_qpkg.yml` (manual `workflow_dispatch`, with optional `version` and `force_build` inputs):

1. It resolves the PicoClaw version (latest `sipeed/picoclaw` release unless one is given). It skips the build if tag `v<version>` already exists, unless `force_build` is set.
2. It downloads the binaries for each QPKG architecture directory: `x86_64`, `arm_64`, and `arm-x41`/`arm-x31` (the last two share one armv7 tarball). It places them in `<arch>/` in a build copy of the repo.
3. It installs QNAP's QDK, runs `qbuild`, renames the outputs to `qnap-agent_<ver>_<arch>.qpkg`, and writes `.md5` files.
4. It **commits a `QPKG_VER` bump to `qpkg.cfg` and pushes it to `main`**, tags `v<ver>`, and creates a **draft** release.

So `QPKG_VER` in `qpkg.cfg` tracks the bundled PicoClaw version, not a separate app version. The CI step titles, `echo` messages, and release-body template are also translation targets.

Local sanity checks:

```sh
for f in package_routines shared/*.sh shared/workspace/tools/safe-rm.sh shared/workspace/skills/qnap-openlist/scripts/openlist.sh; do sh -n "$f"; done
jq empty shared/config/config.json.tpl
```

The scripts run under QTS's BusyBox `/bin/sh`. Keep them POSIX `sh` and avoid bashisms.

## Architecture

QDK packaging: `qpkg.cfg` holds the package metadata. `QDK_DATA_DIR_SHARED="shared"` means the contents of `shared/` become the install root (`${QPKG_ROOT}`, usually `/share/CACHEDEV1_DATA/.qpkg/qnap-agent`). `QDK_DATA_DIR_ICONS="icons"` supplies the App Center icons. Every script resolves `QPKG_ROOT` with `/sbin/getcfg qnap-agent Install_Path -f /etc/config/qpkg.conf` and falls back to the CACHEDEV1 path.

**`package_routines`** contains the QDK install hooks, and its upgrade logic is the part to understand before you edit any workspace file:

- `pkg_pre_install` backs up the user's `workspace/*.md`, `workspace/memory/`, and every skill directory **not** named `qnap-*` to `/tmp/qnap-agent-preserve`.
- `pkg_install` restores that backup over the newly installed defaults. As a result, **on an upgrade the user's existing top-level workspace `.md` files (AGENT, SOUL, TOOLS, IDENTITY, USER, HEARTBEAT) win over the shipped versions**, while `qnap-*` skills are always replaced by the shipped versions. Translated workspace `.md` files reach existing users only on a fresh install. Translated `qnap-*` skills reach everyone.
- It generates `workspace/config.json` from `config/config.json.tpl` only if `config.json` doesn't exist yet, replacing `__QPKG_ROOT__` with `sed`.
- It runs `picoclaw onboard` once, under a temporary `HOME`. The marker file is `workspace/state/onboarded`.
- `repair_qnap_skill_metadata` writes `.skill-origin.json` for each `qnap-*` skill. It reads the description by scraping a line that starts with `description: "` from the skill's `SKILL.md`, so a skill whose description doesn't use that exact form gets an empty description.
- It symlinks `/tmp/picoclaw_media` to `${QPKG_ROOT}/tmp/picoclaw_media`, because the engine hard-codes that path.

**Runtime scripts (`shared/`):**

- `qnap-agent.sh` (`start|stop|restart|status`) is symlinked into `/etc/init.d/qnap-agent`. It starts `picoclaw-launcher -public -port 18800 -console -no-browser <config>` with `HOME` and `PICOCLAW_HOME` set to `workspace/`, and the launcher manages `picoclaw gateway`. Before starting, `validate_config` **refuses to start if `custom_deny_patterns` has fewer than 3 entries** or if the config path is under `/root/.picoclaw`.
- `watchdog.sh` restarts the service if it dies (health check every 60 s). Every 300 s it scans `update/` for a new binary or archive (`.tar.gz`/`.zip`/`.deb`), then backs up, swaps, and restarts, rolling back on failure. `sh watchdog.sh upgrade` triggers a scan immediately. This is the agent's self-upgrade path (see `skills/qnap-knowledge/qnap-agent-upgrade-skill.md`).
- `init-system.sh` collects NAS facts into `workspace/memory/SYSTEM.md` and writes `workspace/state/last_init.txt`. It runs after install and on start when either file is missing.
- Known inconsistency carried over from upstream: `package_routines` creates `log/`, while `qnap-agent.sh` and `watchdog.sh` write to `logs/`.

**Security model** (the project's core concern, given its "closed by default" design): `config.json.tpl` sets `restrict_to_workspace: true` and defines `custom_deny_patterns` and `custom_allow_patterns` as **regexes** for PicoClaw's exec sandbox. Access to `/share/...` is granted by the user adding allow patterns. `workspace/tools/safe-rm.sh` moves deletions to a share's `@Recycle` folder. When translating the template, change only `description`-style text, never pattern strings or keys.

**Agent workspace (`shared/workspace/`):** this is the agent's own prompt material, not developer docs. `AGENT.md`, `SOUL.md`, `IDENTITY.md`, `USER.md`, `TOOLS.md`, and `HEARTBEAT.md` define its behaviour. Skills live under `skills/`:

- `qnap-skills/SKILL.md`: the core skill index.
- `qnap-knowledge/`: the QTS knowledge base. `Readme.md` is its entry point and routes by topic to `qnap-*-skill.md` files. `qnap-forbidden-skill.md` lists operations the agent must never run.
- `qnap-mcp/`: QNAP MCP Assistant (port 8442) tool usage. `qnap-openlist/`: the OpenList API, with `scripts/openlist.sh` doing the work.
- `qnap-auth/` and `qnap-filestation/`: HTTP API references, with sub-files under `references/`.

Skill files use YAML frontmatter with `name:` and `description:`. Cross-references between skills use file names, so a renamed file breaks the routing tables.
