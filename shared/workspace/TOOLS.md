# QNAP Agent Tools

This file describes the main categories of tools the QNAP Agent can call on the current device.

## Built-in commands

- `/sbin/getcfg`
- `docker`
- `df`
- `du`
- `ip`
- `ps`
- `free`
- `uptime`

## QNAP-specific tools

- `/usr/local/cayin/bin/ffmpeg`
- `/usr/local/cayin/bin/ffprobe`

## Local helper directories

- `skills/`: local skill packages
- `memory/`: long-term memory and system snapshots
- `state/`: state markers

For further restrictions and allowed items, go by the tool configuration in `config.json`.
