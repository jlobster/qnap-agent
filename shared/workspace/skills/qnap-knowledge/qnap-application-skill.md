---
name: qnap-application
description: QNAP QTS application service management, including QuMagie photo management (successor to Photo Station), the Video Station, Music Station, and Download Station multimedia suite, the QVR surveillance system, Virtualization Station, and recommended common Docker images.
---

# QNAP Application Service Management

> Scope: QTS 5.x application service layer management
> Use cases: multimedia service configuration, surveillance management, virtualization deployment, container recommendations

---

## 1. Multimedia Suite Overview

### 1.1 Status of QNAP multimedia apps

| App | Function | Status | Recommended alternative |
|---|---|---|---|
| **Photo Station** | Photo management and sharing | **Discontinued in October 2023** | QuMagie, PhotoPrism |
| **Video Station** | Video management and transcoding | Still maintained | Jellyfin, Plex, Emby |
| **Music Station** | Music management and streaming | Still maintained | Navidrome |
| **Download Station** | Downloads (BT/PT/HTTP) | Still maintained | qBittorrent (Docker) |
| **QuMagie** | AI smart photo album (successor to Photo Station) | Officially recommended | PhotoPrism |
| **Qfile** | Mobile file management | Normal | — |

### 1.2 Photo Station discontinuation and migration

**Discontinued on:** October 1, 2023

**Migration option A (officially recommended): migrate to QuMagie**
1. Install QuMagie from App Center (some models need QNAP AI Core)
2. On first launch, choose to import the Photo Station database
3. Photos sync automatically to the QuMagie AI albums

**Migration option B: self-hosted PhotoPrism**
```yaml
services:
  photoprism:
    image: photoprism/photoprism:latest
    container_name: photoprism
    ports:
      - "2342:2342"
    volumes:
      - /share/Container/photoprism/originals:/photoprism/originals
      - /share/Container/photoprism/storage:/photoprism/storage
    restart: unless-stopped
```

### 1.3 Video Station hardware transcoding

- **Intel QuickSync**: supports H.264/H.265 real-time transcoding, reducing CPU load
- **NVIDIA GPU**: needs the NVIDIA driver QPKG + container passthrough
- ARM NAS: generally do not support hardware transcoding

---

## 2. Media Server Comparison (third-party)

| | Plex | Emby | Jellyfin |
|---|---|---|---|
| Cost | Free + paid (Plex Pass) | Free + paid (Premiere) | Completely free and open source |
| Hardware transcoding | Needs Plex Pass | Needs Premiere | Free support |
| Interface | Most polished | Second | Full-featured |
| Recommendation | High (subscription users) | Medium | High (no subscription needed) |

### 2.1 Jellyfin deployment (recommended)

```sh
# Check Jellyfin status
docker ps | grep -i jellyfin
docker logs jellyfin 2>/dev/null | tail -30
ss -tlnp | grep :8096

# Compose configuration reference
# Map the media library paths to the actual directories under /share/
```

### 2.2 Plex check

```sh
# Check how Plex is installed (QPKG or Docker)
QPKG_NAME="PlexMediaServer"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf 2>/dev/null)

if [ -n "${QPKG_ROOT}" ]; then
    echo "Plex QPKG install path: ${QPKG_ROOT}"
    ls "${QPKG_ROOT}"
else
    echo "Plex is not installed as a QPKG, checking Docker..."
    docker ps | grep -i plex
fi

# Plex port (default 32400)
ss -tlnp | grep :32400
```

---

## 3. Backing Up QuMagie Face Data

QuMagie's face recognition data is stored at a specific path and is lost after a system upgrade or reset, so back it up separately:

```sh
QPKG_ROOT=$(/sbin/getcfg QuMagie Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
ls "${QPKG_ROOT}" 2>/dev/null

# Find face data files
find /share -name "*.facev*" -o -name "face_*.db" 2>/dev/null | head -10
```

---

## 4. Common Docker Image Reference

| Image | Purpose | Port | Notes |
|---|---|---|---|
| **homeassistant/home-assistant** | Smart home | 8123 | Must run in privileged mode |
| **portainer/portainer-ce** | Docker visual management | 9000/9443 | Set a strong password on first login |
| **linuxserver/jellyfin** | Media service | 8096/8920 | Media library paths must be configured |
| **linuxserver/plex** | Media service | 32400 | Hardware transcoding needs Plex Pass |
| **nginx** | Web reverse proxy | 80/443 | Persist the configuration files |
| **postgres** | Database | 5432 | Persist the data directory to a storage volume |
| **redis** | Cache | 6379 | In-memory database, mind persistence |
| **grafana/grafana** | Monitoring dashboard | 3000 | Can connect to Prometheus |
| **adguard/adguardhome** | DNS ad blocking | 53/3000 | Needs privileged mode, watch for DNS conflicts |
| **mariadb** | Database | 3306 | Persist the configuration files |
| **nextcloud** | Private cloud drive | 80 | For large deployments an external MariaDB is recommended |

---

## 5. QVR Surveillance System

### 5.1 QVR product line

| Product | Positioning | Channels |
|---|---|---|
| **QVR Pro** | Professional surveillance (recommended) | 64 channels |
| **QVR Guard** | 24/7 recording surveillance | High reliability |
| **QVR Face** | AI face recognition | 8 channels free |
| **QVR Human** | People counting | Needs the AI module |

> QVR Pro is recommended on QuTS hero systems (ZFS snapshot support, safer data).

### 5.2 QVR initial configuration path

```text
App Center → install QVR Pro
QVR Pro → Camera Management → Add Camera
```

**⚠️ WEB UI first principle:** all QVR recording schedules, event rules, and camera configuration must be done through the QVR GUI; creating or modifying surveillance tasks from the command line is forbidden.

### 5.3 QVR status queries

```sh
QPKG_NAME="QVRPro"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "QVR Pro path: ${QPKG_ROOT}"

# Check QVR service status (read-only query)
${QPKG_ROOT}/QVRPro.sh status 2>/dev/null || \
    ps aux | grep -i qvr | grep -v grep | head -5

# Check the recording storage path
ls /share/*/QVRPro/ 2>/dev/null | head -10
```

---

## 6. Virtualization Station

### 6.1 Check hardware virtualization support

```sh
# Check whether the CPU supports virtualization
cat /proc/cpuinfo | grep -E 'vmx|svm'
# Output with vmx (Intel) or svm (AMD) → supported
# No output → the CPU does not support virtualization, cannot run Windows VMs
```

### 6.2 Virtual machine status queries

```sh
QPKG_NAME="VirtualizationStation"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "VS path: ${QPKG_ROOT}"

# Virtual machine list (read-only query)
ls /share/Container/VS/ 2>/dev/null | head -10
```

**Note:** creating, configuring, and starting/stopping virtual machines should be done through the Virtualization Station GUI first.

---

## 7. Download Station Troubleshooting

Download Station accessing the disk continuously can prevent the disks from spinning down.

```sh
# Check whether Download Station is running
QPKG_NAME="DownloadStation"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
${QPKG_ROOT}/DownloadStation.sh status 2>/dev/null

# View download directory usage
ls /share/Download/ 2>/dev/null | head -10
df -h /share/Download/ 2>/dev/null
```

---

## 8. Safety Requirements

- Querying app status and logs: read-only, no confirmation needed
- Stopping/starting apps (other than the agent itself): must confirm
- Deleting containers or virtual machines: must confirm
- Anything configurable in the WEB UI: guide the user to do it in the interface, do not do it on their behalf
