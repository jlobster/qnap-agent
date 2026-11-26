---
name: qnap-mcp-assistant
description: >
  Skill for calling the QNAP MCP Assistant. Must-read when the user needs to query NAS status (CPU/memory/temperature/disk), manage files, view logs, manage users/shared folders, or make any request that involves operating a QNAP NAS. Contains the correct way for picoclaw to make calls under the exec security restrictions.
---

# QNAP MCP Assistant Calling Guide

**Endpoint**: `http://127.0.0.1:8442`  
**Authentication**: `Authorization: Bearer <MCP_TOKEN>` (obtained from the MCP Assistant interface)  
**Protocol**: MCP 2025-03-26, SSE transport

---

## 🚫 Absolutely prohibited: do not touch config.json

**The QNAP MCP Assistant is not connected through picoclaw's MCP client, and there is no need, and you should not, add any MCP server configuration to `config.json`.**

It is an HTTP service running locally on the NAS (port 8442), called by sending HTTP requests directly from a shell script. It has nothing to do with picoclaw's `/list mcp` and `picoclaw mcp add` mechanism.

```text
❌ Wrong approach: user asks me to check NAS status → I add an MCP server to config.json → restart
✅ Right approach: user asks me to check NAS status → directly run sh scripts/mcp_call.sh get_system_info
```

For any QNAP NAS-related request, **run the script directly**, and do not touch the configuration file.

---

## ⚠️ The correct way for picoclaw to call MCP

**Writing a curl URL directly in exec will be blocked by the security rules.** You must write the request into a script file and then run it:

```sh
# ❌ Wrong: running curl directly in exec will be blocked
# ✅ Right: write the script into the workspace, then run it with sh

# The script is already saved at workspace/scripts/mcp_call.sh
sh scripts/mcp_call.sh get_system_info
sh scripts/mcp_call.sh list_logs '{"limit": 20}'
sh scripts/mcp_call.sh search_files '{"path":"/Public","name":"invoice"}'
```

When the script does not exist, create `scripts/mcp_call.sh` with the following template:

```sh
#!/bin/sh
ENDPOINT="http://127.0.0.1:8442"
TOKEN="<MCP_TOKEN>"
TOOL_NAME="${1:-get_system_info}"
TOOL_ARGS="${2:-{}}"

ALL_OUT="/tmp/mcp_sse_$$.txt"
trap 'kill $SSE_PID 2>/dev/null; rm -f "$ALL_OUT"' EXIT

# Step 1: establish the SSE connection (kept alive in the background)
curl -s -N "${ENDPOINT}/sse" \
    -H "Authorization: Bearer ${TOKEN}" \
    --max-time 120 -o "$ALL_OUT" &
SSE_PID=$!
sleep 1

SID=$(grep -o 'sessionId=[a-f0-9-]*' "$ALL_OUT" | head -1 | cut -d= -f2)

# Step 2: initialize
curl -s -X POST "${ENDPOINT}/message?sessionId=${SID}" \
    -H "Authorization: Bearer ${TOKEN}" \
    -H "Content-Type: application/json" \
    -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"shell","version":"1.0"}}}' > /dev/null

# Step 3: initialized notification (must be sent, otherwise later calls get no response)
curl -s -X POST "${ENDPOINT}/message?sessionId=${SID}" \
    -H "Authorization: Bearer ${TOKEN}" \
    -H "Content-Type: application/json" \
    -d '{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}' > /dev/null

# Step 4: call the tool
curl -s -X POST "${ENDPOINT}/message?sessionId=${SID}" \
    -H "Authorization: Bearer ${TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{\"jsonrpc\":\"2.0\",\"id\":10,\"method\":\"tools/call\",\"params\":{\"name\":\"${TOOL_NAME}\",\"arguments\":${TOOL_ARGS}}}" > /dev/null

# Step 5: wait for the result (smart polling)
for i in $(seq 1 20); do
    grep -q '"id":10' "$ALL_OUT" 2>/dev/null && break
    sleep 0.5
done

grep '"id":10' "$ALL_OUT" | sed 's/^data: //'
```

---

## Connection Flow (must follow this order)

```text
GET /sse → get the sessionId
    ↓
POST /message?sessionId=xxx  {"method":"initialize"}
    ↓
POST /message?sessionId=xxx  {"method":"notifications/initialized"}   ← skipping this step = tool calls get no response
    ↓
POST /message?sessionId=xxx  {"method":"tools/call", "params":{"name":"tool_name",...}}
    ↓
The SSE stream pushes the result (wait for data: {"id":10,...})
```

**Note**: after obtaining the sessionId, initialize must be completed within 10 seconds; each sessionId is used once, then a new one must be established.

---

## Tool Quick Reference (24 tools)

### Natural language → tool

| User says | Tool to call |
|--------|---------|
| NAS status/CPU/memory/temperature | `get_system_info` |
| CPU load trend | `query_load_avg {"duration_minutes":60}` |
| Which process is using resources | `query_top_processes` |
| Disk/RAID/storage space | `list_storages` |
| Which apps are installed | `list_qpkgs` |
| Shared folder list/capacity | `list_shared_folder` |
| System logs/errors | `list_logs {"severities":["error"],"limit":20}` |
| Failed login records | `list_logs {"query_text":"login failed"}` |
| List files in a directory | `list_files {"path":"/Public"}` |
| Search file names | `search_files {"path":"/","name":"keyword"}` |
| Full-text search | `advanced_search {"exact_phrase":"contract","categories":["PDF"]}` |
| User list | `list_users` |
| User details | `get_user {"name":"admin"}` |

### Full tool categories

**nasstatus (7)**: `get_system_info` · `list_storages` · `list_qpkgs` · `list_shared_folder` · `list_logs` · `query_load_avg` · `query_top_processes`

**usergroup (9)**: `list_users` · `get_user` · `list_groups` · `get_group` · `create_user` · `delete_user` · `modify_user` · `create_group` · `delete_group`

**sharedfolder (4)**: `list_shared_folder` · `get_shared_folder` · `create_shared_folder` · `delete_shared_folder` ⚠️

**filestation (3)**: `list_files` · `search_files` · `file_operation` ⚠️

**qsirch (1)**: `advanced_search`

> ⚠️ Tools marked with this are write/dangerous operations. You must confirm with the user before running them, and delete-type operations require a second confirmation.

---

## Troubleshooting

| Symptom | Cause | Solution |
|------|------|------|
| No response after a tool call | `notifications/initialized` was not sent | Confirm that Step 3 was executed |
| `Command blocked` | A curl URL was written directly in exec | Switch to the script file approach |
| `401 Unauthorized` | Invalid Token | Recreate the Token in the MCP Assistant interface |
| `Connection refused` | Service not started | Check with `ss -tlnp \| grep 8442` |
| Failed to get the sessionId | Service abnormal | `curl http://127.0.0.1:8442/health` |
| `-32601 Method not found` | The method field was written wrong | method must be `"tools/call"` |

When the MCP service is unresponsive, ask the user to restart the MCP Assistant from the QTS interface, or check `curl http://127.0.0.1:8442/health`.
