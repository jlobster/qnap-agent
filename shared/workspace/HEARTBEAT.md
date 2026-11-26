# Scheduled Heartbeat Inspection Tasks

Each time a heartbeat is triggered, perform the following checks in order. When a problem is found, notify the user through the configured channel.

## 1. Disk space check

Run `df -h /share/` to check the usage of each volume.
- Usage > 85%: send a warning notification
- Usage > 95%: send an urgent notification, prompting the user to clean up immediately
- Record the check results in memory/heartbeat-disk.md

## 2. Docker container status check

Run `docker ps -a --format "{{.Names}}\t{{.Status}}"` to check all containers.
- On finding a container in "Exited" status: record the container name and check whether this is normal (except containers the user has configured to stay stopped permanently)
- On finding "Restarting" status: notify immediately, as the container may be faulty
- Append the results to memory/heartbeat-docker.md

## 3. System memory check

Run `free -m` to view memory usage.
- Available memory < 200MB: send a warning
- Record in memory/heartbeat-memory.md

## 4. System log anomaly scan

Check the last 100 lines of `/var/log/messages` or `dmesg`, looking for the keywords:
`error`, `fail`, `panic`, `critical`, `oom`
When an anomaly is found, excerpt it and notify the user.

## 5. Update the agent run status

Write the heartbeat timestamp to state/last_heartbeat.txt
Format: `yyyy-mm-dd HH:MM:SS`

---

*The heartbeat interval is controlled by config.json heartbeat.interval (default 1800 seconds = 30 minutes)*
