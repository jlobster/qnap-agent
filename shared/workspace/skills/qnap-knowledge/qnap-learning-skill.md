---
name: qnap-learning
description: Organize newly discovered QNAP/QTS knowledge into reusable, shareable local skill packages.
---

# QNAP Learned-Skill Organization Guidelines

> Scope: capturing new knowledge that qnap-agent learns during use
> Use cases: organizing troubleshooting experience, command patterns, path rules, and precautions into long-term reusable skill packages

---

## 1. When to Create a Learned Skill

These cases are suitable for capturing as a learned skill:

- A newly discovered alternative way to run a QTS command
- A stable troubleshooting procedure for a class of faults
- A path rule or deployment convention
- How to use a QNAP component
- A fixed handling pattern for a kind of Docker, sharing, media, or network problem

These cases do not need a separate skill:

- One-off temporary task records
- Content with obviously device-private information
- Paths or implementation details that can be seen directly in the code

---

## 2. Skill Package Directory

Learned skills are all placed in:

```text
workspace/skills/qnap-learned-<topic>/
```

Directory structure:

```text
workspace/skills/qnap-learned-<topic>/
+-- SKILL.md
+-- .skill-origin.json
```

---

## 3. Naming Rules

- Use lowercase letters, digits, and hyphens only
- Focus on one topic at a time
- The name should show its purpose

Examples:

- `qnap-learned-docker-log-troubleshooting`
- `qnap-learned-smb-access-check`
- `qnap-learned-media-probe-workflow`

---

## 4. Privacy Rules

Remove this information before saving:

- NAS serial number
- Hostname
- Public IP, LAN IP
- Domain name
- Username
- Token
- API Key
- Shared folder names with personal meaning
- Specific media file names

Suggested replacement placeholders:

- `<nas-host>`
- `<share-name>`
- `<domain>`
- `<container-name>`
- `<qpkg-root>`

---

## 5. What SKILL.md Should Contain

Suggested structure:

1. Scope
2. Trigger scenarios
3. Background
4. Procedure
5. Command examples
6. Risks and confirmation requirements

Example template:

```markdown
---
name: qnap-learned-<topic>
description: <one-sentence description of the purpose>
---

# <Title>

> Scope: <scope>
> Use cases: <use cases>

## 1. Background

Explain why this skill is needed.

## 2. Procedure

1. What to do first
2. What to do next
3. What to confirm last

## 3. Command Examples

```sh
<command example>
```

## 4. Safety Requirements

- Which operations need confirmation first
- Which paths must not be hardcoded
```json

---

## 6. .skill-origin.json Template

```json
{
  "version": 1,
  "origin_kind": "qnap_agent_learned",
  "registry": "qnap-agent-local-learning",
  "slug": "qnap-learned-<topic>",
  "registry_url": "local://qnap-agent/learned/qnap-learned-<topic>",
  "installed_version": "1.0.0",
  "installed_at": 0
}
```

---

## 7. Update Rules

- If a skill on the same topic already exists, update it first; do not create a duplicate directory
- When content grows, keep splitting it by topic
- Write all paths as real paths based on `${QPKG_ROOT}` wherever possible
- When third-party QPKG apps are involved, first state how to resolve `qpkg.conf` dynamically and the lookup steps
- Treat third-party app directories as read-only; do not modify them without authorization

Example of a dynamic third-party QPKG path:

```sh
QPKG_NAME="container-station"
QPKG_DIR=$(/bin/sed -nr ":s /^\[$QPKG_NAME\]/ b o; n; b s; :o n; /^\[/ q; /^Install_Path[ ]*=/ {s/.*=[ ]*// p; q;} b o;" "/etc/config/qpkg.conf")
```

Current qnap-agent path baseline:

```text
${QPKG_ROOT}/qnap-agent.sh
${QPKG_ROOT}/init-system.sh
${QPKG_ROOT}/watchdog.sh
${QPKG_ROOT}/workspace/
${QPKG_ROOT}/update/
${QPKG_ROOT}/backup/
${QPKG_ROOT}/run/
${QPKG_ROOT}/log/
${QPKG_ROOT}/tools/
```

---

## 8. Quality Requirements

- Express things clearly (in Chinese)
- Cover the key points completely
- Commands should be directly usable as reference
- Do not write vague summaries
- Do not keep outdated paths
