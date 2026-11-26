---
name: qnap-docker
description: Rules for managing, troubleshooting, and deploying Docker and Container Station on QNAP QTS. Includes Portainer integration and key points for migrating to Container Station 3.
---

# QNAP Docker Container Management

> Applies to: QNAP Container Station 3 / Docker CE on QTS 5.x
> Use cases: deploying and managing containers, troubleshooting, maintaining Compose projects

---

## 1. QNAP Docker Environment Overview

QNAP provides Docker support through **Container Station**, which uses Docker CE underneath.

**⚠️ Key change: points for upgrading to Container Station 3 (CS3)**

Container Station 3 differs from CS2 in major ways:
- **Command change**: `docker-compose` is deprecated; use `docker compose` (note: a space in the middle, not a hyphen)
- **docker compose PATH issue**: after installing CS3, `docker compose` may not be found over SSH, so the PATH needs updating:
  ```sh
  # Check the actual Container Station path
  QPKG_NAME="container-station"
  QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)
  echo "${QPKG_ROOT}"
  
  # If docker compose cannot be found, add the path temporarily
  export PATH=$PATH:${QPKG_ROOT}/bin:${QPKG_ROOT}/usr/local/lib/docker/cli-plugins
  
  # Verify
  docker compose version
  ```
- **LXC support removed**: CS3 no longer supports LXC containers, so existing LXC containers must be migrated
- **CS2 container migration**: containers created in CS2 are visible in CS3 but their Compose configuration cannot be edited directly; rebuilding them in CS3 is recommended

```sh
QPKG_NAME="container-station"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)
echo "Container Station path: ${QPKG_ROOT}"
ls "${QPKG_ROOT}"/*.sh 2>/dev/null
```

Common information:
- Docker socket: `/var/run/docker.sock`
- Compose command: `docker compose` (CS3, note the space)
- Container mount paths: prefer shared folders under `/share/`

---

## 2. Choosing Between Container Station and Portainer

**Container Station 3 (CS3) built-in management interface:**
- Pros: natively integrated with QTS, simple to install, beginner-friendly
- Cons: limited features, Compose editing is not flexible enough, cross-version migration is troublesome

**Portainer (recommended for advanced users):**
- Pros: more complete features, flexible Compose management, easier log viewing, supports templates
- Cons: needs a separate install, slightly steeper learning curve

**Rule of use: do not mix the two to manage the same container.**
- Containers created in CS3 show up in Portainer as "limited" (read-only) and cannot be modified in Portainer
- Containers created in Portainer can be viewed in CS3 but not edited
- Pick one tool and stick with it; do not cross over

**Installing Portainer (via Docker Compose):**
```yaml
services:
  portainer:
    image: portainer/portainer-ce:latest
    container_name: portainer
    restart: unless-stopped
    ports:
      - "9000:9000"
      - "9443:9443"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /share/portainer/data:/data
```

---

## 3. Checking Container Status

```sh
docker ps
docker ps -a
docker ps -a --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}\t{{.Image}}"
docker inspect <container name or ID>
docker logs <container name>
docker logs --tail 100 <container name>
docker logs --tail 100 -f <container name>
docker stats --no-stream
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}\t{{.BlockIO}}"
```

---

## 4. Container Lifecycle Management

```sh
docker start <container name>
docker stop <container name>
docker stop -t 0 <container name>        # Stop immediately, no wait
docker restart <container name>
docker rm <container name>               # Remove a stopped container
docker rm -f <container name>            # Force remove (do not run without confirmation)
```

---

## 5. Docker Compose Project Management

```sh
cd /share/<project directory>

# Validate the configuration file before doing anything
docker compose config

docker compose up -d
docker compose down
docker compose restart
docker compose pull && docker compose up -d   # Update images
docker compose ps
docker compose logs
docker compose logs -f <service name>
docker compose restart <service name>

# Note: after CS3, confirm that the docker compose command works over SSH (see the PATH notes above)
# docker-compose (the hyphenated version) is deprecated in CS3
```

---

## 6. Image Management

```sh
docker images
docker images --format "table {{.Repository}}:{{.Tag}}\t{{.Size}}" | sort -k2 -h
docker pull <image name>:<tag>
docker rmi <image name>:<tag>        # Confirm before removing
docker image prune               # Clean up dangling images (safe)
docker image prune -a            # Clean up all unused images (after confirmation)
```

---

## 7. Volumes and Networks

```sh
docker volume ls
docker volume inspect <volume name>
docker system df -v | grep -A 20 "VOLUME NAME"
docker network ls
docker network inspect <network name>
```

---

## 8. Entering a Container

```sh
docker exec -it <container name> /bin/sh
docker exec -it <container name> /bin/bash
docker exec --user root -it <container name> /bin/sh
docker exec <container name> env
```

---

## 9. QNAP Deployment Rules

### 9.1 Volume mount paths

```yaml
services:
  myapp:
    volumes:
      - /share/myapp/data:/app/data     # Recommended: /share/ paths
      - /share/myapp/config:/app/config
      # Avoid mounting system directories such as /tmp/, /etc/, /bin/
      # Avoid mounting /root/ (RAM disk, vanishes after reboot)
```

### 9.2 Port mapping

```yaml
services:
  myapp:
    ports:
      - "127.0.0.1:8080:8080"   # Local access only
      - "0.0.0.0:8080:8080"     # Reachable on the LAN (same as "8080:8080")
```

### 9.3 Restart policy

```yaml
services:
  myapp:
    restart: unless-stopped    # Recommended: no automatic restart after a manual stop
    # restart: always           # Use with care: can cause restart storms
```

### 9.4 Resource limits (keep a single container from exhausting resources)

```yaml
services:
  myapp:
    deploy:
      resources:
        limits:
          cpus: '2.0'
          memory: 2G
```

### 9.5 Log size limits (keep logs from filling the RAM disk or the disk)

```yaml
services:
  myapp:
    logging:
      driver: "json-file"
      options:
        max-size: "100m"   # Max 100MB per log file
        max-file: "3"      # Keep at most 3 log files
```

**Important**: without a log size limit, the logs of a long-running container grow without bound and may fill the `/` RAM disk.

### 9.6 Recommended directory structure

```sh
# Recommended: create a dedicated docker shared folder
# /share/docker/
#   appdata/   ← Data and configuration for each container (one subdirectory per container name)
#   compose/   ← Compose project files (can be version-managed with git)
#   secrets/   ← Sensitive files such as passwords and API keys (do not put in git)

mkdir -p /share/docker/appdata /share/docker/compose /share/docker/secrets

# Create the data directory for a container
mkdir -p /share/docker/appdata/jellyfin
```

### 9.7 CS3 Compose project path (projects created in the GUI)

```sh
# Applications (Compose projects) created in the CS3 GUI are stored at:
/share/Container/container-station-data/application/

# Structure of each project:
# /share/Container/container-station-data/application/<project name>/
# ├── docker-compose.yml   ← Compose configuration
# └── qnap.json           ← QNAP metadata (do not edit by hand)

# List all CS3 projects
ls /share/Container/container-station-data/application/

# View a project's compose configuration (read-only viewing is fine)
cat /share/Container/container-station-data/application/<project name>/docker-compose.yml

# ⚠️ Warning: after docker-compose.yml is edited outside the GUI, the project shows as "Invalid" in the CS3 GUI
# From then on it can only be managed over SSH with docker compose commands, and can no longer be edited through the GUI
# Choose one way of managing it; do not mix the GUI and SSH
```

---

## 10. Troubleshooting

### 10.1 Container will not start

```sh
docker logs <container name>
docker inspect <container name> | grep -E '"ExitCode"|"Error"|"OOMKilled"'
ss -tlnp | grep <port number>       # Check whether the port is occupied
ls -la /share/<path>           # Does the mount path exist
docker images | grep <image name>  # Does the image exist

# Exit code reference
# 0=normal / 1=application error / 125=Docker error / 137=OOM (out of memory) / 139=segmentation fault
```

### 10.2 Container restarts frequently

```sh
docker inspect <container name> | grep RestartCount
docker logs -f <container name>
docker update --restart=no <container name>   # Pause automatic restart while debugging
# Test manually (override the entrypoint)
docker run --rm -it --entrypoint /bin/sh <image name>
```

### 10.3 Insufficient disk space

```sh
docker system df
docker system df -v
docker image prune               # Dangling images (safe)
docker container prune           # Stopped containers (after confirmation)
docker volume prune              # Unused volumes (dangerous! confirm the data first)
docker system prune              # Clean up everything (after confirmation)
```

**Warning:** `docker volume prune` may delete volumes that contain data. Always confirm before running it.

### 10.4 docker compose command not found (after upgrading to CS3)

```sh
# Confirm the CS3 install path
QPKG_NAME="container-station"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)

# Use the full path directly (most reliable)
"${QPKG_ROOT}/bin/docker" compose ps

# Or append to the end of /etc/profile (takes effect in new SSH sessions)
echo "export PATH=\$PATH:${QPKG_ROOT}/bin:${QPKG_ROOT}/usr/local/lib/docker/cli-plugins" >> /etc/profile
```

### 10.5 Container cannot reach the internet / DNS problems

```sh
docker network inspect bridge | grep -E 'Subnet|Gateway'
docker exec <container name> cat /etc/resolv.conf
docker exec <container name> ping -c 3 8.8.8.8
```

If DNS is not passed into the container, specify it in Compose:
```yaml
services:
  myapp:
    dns:
      - 8.8.8.8
      - 1.1.1.1
```

---

## 11. Safety Requirements

- Querying container status and logs: read-only, no confirmation needed
- Stopping or restarting containers: confirmation required (it affects running services)
- Deleting containers and data volumes: confirmation required; volume data may be unrecoverable
- `docker system prune`: confirmation required
- Do not install Docker-related dependencies through apt/yum/opkg

---

## 12. Docker Image Source (Registry Mirror) Configuration

Docker Hub is unreliable from networks in mainland China. Configuring a registry mirror speeds up pulls.

### 12.1 Configure through the Container Station GUI (recommended)

```text
Container Station → Preferences → Registry Server
→ Click "+" to add a mirror address
→ Enter the mirror address (such as https://mirror.example.com)
→ OK → restart Container Station
```

### 12.2 Modify through the configuration file

The Docker configuration file path in CS3:

```sh
# Locate the configuration file
QPKG_ROOT=$(/sbin/getcfg container-station Install_Path -f /etc/config/qpkg.conf)
echo "${QPKG_ROOT}"
ls "${QPKG_ROOT}/etc/"

# The configuration file is usually at
cat "${QPKG_ROOT}/etc/docker.json" 2>/dev/null
# or
cat "${QPKG_ROOT}/var/container-station-data/etc/docker.json" 2>/dev/null
```

**Modification format (back up the original file before changing it):**

```json
{
  "registry-mirrors": [
    "https://your_mirror_address"
  ]
}
```

**Restart Container Station after the change:**

```sh
/etc/init.d/container-station.sh restart
```

### 12.3 Verify the mirror is in effect

```sh
docker info | grep -A 5 "Registry Mirrors"
# If the configured address is listed, it is in effect
```

**Note:** Modifying docker.json is a gray-area operation. Back up the original file before running it, and make sure the user is aware. The container configuration file path varies by CS version, so always confirm the actual path through getcfg first.
