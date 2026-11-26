---
name: qnap-network
description: QNAP QTS network status, ports, DNS, service listening, connectivity diagnosis, SMB/NFS/FTP service troubleshooting, remote access options, and VPN configuration.
---

# QNAP Network Management and Diagnostics

> Scope: QTS 5.x network configuration, connectivity diagnosis, service ports
> Use cases: network troubleshooting, port queries, connection tests, remote access configuration

---

## 1. Querying Network Status

```sh
ip addr show
ip route show
ip addr show eth0
ethtool eth0 2>/dev/null | grep -E 'Speed|Duplex|Link'
cat /etc/resolv.conf
cat /etc/hosts
cat /proc/net/bonding/bond0 2>/dev/null   # link aggregation status
ip -s link show
```

---

## 2. Querying Ports and Services

```sh
netstat -tlnp 2>/dev/null || ss -tlnp
netstat -ulnp 2>/dev/null || ss -ulnp
ss -tlnp | grep :8080
ss -tlnp | grep :445
docker ps --format "{{.Names}}: {{.Ports}}"
```

---

## 3. Connectivity Tests

```sh
ping -c 4 8.8.8.8
nslookup google.com
nslookup google.com 8.8.8.8
curl -I --connect-timeout 5 https://www.google.com
nc -zv 192.168.1.100 445 2>&1
nc -zv 192.168.1.100 22 2>&1
```

---

## 4. QNAP Network Configuration Files

```sh
cat /etc/config/network.conf
/sbin/getcfg eth0 IPAddress -f /etc/config/network.conf
/sbin/getcfg eth0 Netmask -f /etc/config/network.conf
/sbin/getcfg eth0 Gateway -f /etc/config/network.conf
/sbin/getcfg eth0 DHCP -f /etc/config/network.conf
/sbin/getcfg Network DNS -f /etc/config/uLinux.conf 2>/dev/null
```

---

## 5. Common Service Port Quick Reference

| Service | Default port | Protocol |
|---|---|---|
| QTS web administration | 8080 / 443 | TCP |
| SSH | 22 | TCP |
| FTP | 21 | TCP |
| FTP passive mode | 55536-56559 | TCP |
| Samba/SMB | 445 | TCP |
| NFS | 2049 | TCP/UDP |
| NFS rpcbind | 111 | TCP/UDP |
| WebDAV | 8080/443 | TCP |
| DLNA | 1900 | UDP |
| Plex | 32400 | TCP |
| Emby / Jellyfin | 8096 | TCP |
| iSCSI | 3260 | TCP |
| RTRR | 8899 | TCP |
| QVPN WireGuard | 51820 | UDP |
| QVPN OpenVPN | 1194 | UDP |
| Tailscale | 41641 | UDP |

---

## 6. Querying Firewall Status (read-only)

```sh
iptables -L -n -v 2>/dev/null
iptables -L INPUT -n -v 2>/dev/null
iptables -t nat -L -n -v 2>/dev/null
# Never run iptables -F
```

---

## 7. SMB / Samba Troubleshooting

### 7.1 Service status

```sh
/etc/init.d/smbd status 2>/dev/null
ss -tlnp | grep -E ':139|:445'
smbstatus 2>/dev/null | head -40
testparm 2>/dev/null | head -40
grep -E '^\[|path|valid users|guest|writeable' /etc/config/smb.conf | head -60
```

### 7.2 Windows 11 24H2 SMB compatibility problems (frequent failure, widespread since October 2024)

Windows 11 24H2 enforces two SMB security policies by default, causing many QNAP users to suddenly lose access to shares or see a sharp speed drop.

**Problem 1: SMB signing drops speed from 100 MB/s to 10-15 MB/s**

Diagnosis:
```powershell
# Run on the Windows side (administrator PowerShell)
Get-SmbClientConfiguration | Select RequireSecuritySignature
# If it returns True, this is the problem
```

Fix A (recommended, enable signing support on the QNAP side):
```text
QTS GUI → Control Panel → Network & File Services → Windows Sharing (Samba)
→ Advanced Settings → SMB signing → choose "Sign if the client requires it"
```

Fix B (disable required signing on the Windows side, acceptable on an internal network):
```powershell
# Run in an administrator PowerShell
Set-SmbClientConfiguration -RequireSecuritySignature $false

# Or via the registry (takes effect immediately, no reboot needed)
reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters" /v RequireSecuritySignature /t REG_DWORD /d 0 /f
reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" /v RequireSecuritySignature /t REG_DWORD /d 0 /f
```

**Problem 2: guest accounts being disabled by default makes Windows 11 Pro completely unable to connect (error: network path not found)**

Diagnosis:
```powershell
Get-SmbClientConfiguration | Select EnableInsecureGuestLogons
# If it returns False and the NAS uses guest access, this is the problem
```

Fix:
```powershell
Set-SmbClientConfiguration -EnableInsecureGuestLogons $true
```

**Long-term solution (the most thorough):** create a separate account on the QNAP for every user who needs to access shares, and do not rely on guest access. This is fully compatible with the new security policies in Windows 11 24H2 and is also more secure.

**Check the Windows version number:**
```text
Run → winver → check the Build number; 26100.x is 24H2
```

### 7.3 Other SMB speed problems

- **SMB protocol version**: confirm QNAP has SMB3.1.1 enabled (Control Panel → Samba → highest protocol version)
- **Jumbo Frame**: the MTU on the NAS, the switch, and the PC must all be set to 9000, otherwise it ends up slower
- **Slow small-file transfers**: SMB has heavy metadata overhead for small files (<1MB), which cannot be avoided; for many-small-file scenarios consider rsync or iSCSI
- **Office files report Access Denied on save**: usually an Oplocks conflict; turn off Oplocks in the Samba advanced settings

---

## 8. NFS Troubleshooting

```sh
/etc/init.d/nfsd status 2>/dev/null
showmount -e localhost 2>/dev/null
ss -tlnp | grep ':2049'
exportfs -v 2>/dev/null
cat /etc/config/nfs.conf 2>/dev/null

# Mounting from macOS must add resvport (otherwise permission denied)
# sudo mount -t nfs -o resvport <NAS_IP>:/share/<share-name> /Volumes/mnt
```

NFS permission problem: the QTS NFS configuration needs "allow connections from non-standard ports" turned on, because macOS uses privileged ports (<1024) by default.

---

## 9. Remote Access Options

**Core principle: never expose the NAS administration ports (8080/443) directly to the internet; this is the number-one entry point for ransomware.**

| Option | Security | Difficulty | Description |
|---|---|---|---|
| **Tailscale** | ★★★★★ | Very low | Zero configuration, no port forwarding, works across CGNAT, free for personal use |
| QVPN WireGuard | ★★★★★ | Medium | Natively integrated, needs only one UDP port |
| ZeroTier | ★★★★ | Low | Similar to Tailscale, the control plane can be self-hosted |
| QVPN OpenVPN | ★★★★ | Fairly complex | Wide compatibility |
| myQNAPcloud Link | ★★★ | Very low | QNAP relay, speed limited, suited to emergencies |
| Direct port forwarding | ★ | Very low | **Strictly forbidden, high risk** |

### 9.1 Installing Tailscale (the most recommended remote access option)

**Method A: install directly from App Center:**
```text
App Center → Communications → Tailscale → Install → Open → Connect
After signing in to your Tailscale account, the NAS joins the Tailnet and can be reached from any authorized device
```

**Method B: install with Docker (supports authkey automatic authentication, good for headless setup):**
```yaml
services:
  tailscale:
    image: tailscale/tailscale:stable
    container_name: tailscale
    network_mode: host            # Key: must be host mode, NAT mode does not work
    restart: unless-stopped
    volumes:
      - /share/tailscale/state:/var/lib/tailscale
      - /dev/net/tun:/dev/net/tun
    cap_add:
      - NET_ADMIN
      - NET_RAW
    environment:
      - TS_AUTH_KEY=<generate from Tailscale Admin Console → Settings → Keys>
      - TS_STATE_DIR=/var/lib/tailscale
```

**Tailscale usage notes:**
- In container mode, `TS_AUTH_KEY` supports a reusable key, avoiding re-authentication on every restart
- The App Center version lets you see the connection status directly in the QTS interface
- The Subnet Router feature lets all Tailscale devices reach the whole internal network; it needs CLI configuration:
  ```sh
  # Get the Tailscale CLI path
  echo $(getcfg SHARE_DEF defVolMP -f /etc/config/def_share.info)/.qpkg/Tailscale/
  # Enable the subnet router
  <tailscale_path>/tailscale up --advertise-routes=192.168.1.0/24
  ```

### 9.2 QVPN WireGuard check

```sh
ss -ulnp | grep :51820
QPKG_DIR=$(/bin/sed -nr ":s /^\[QVPN\]/ b o; n; b s; :o n; /^\[/ q; /^Install_Path[ ]*=/ {s/.*=[ ]*// p; q;} b o;" "/etc/config/qpkg.conf")
ls "${QPKG_DIR}" 2>/dev/null
```

---

## 10. myQNAPcloud Security Configuration

```sh
/sbin/getcfg myQNAPcloud AutoRouterConfig -f /etc/config/uLinux.conf 2>/dev/null
```

Must-do for security: turn off myQNAPcloud automatic router configuration (that is, turn off UPnP automatic port mapping).

---

## 11. HDD Standby (Disk Spin-Down) Diagnosis

Common root causes of disks not being able to spin down:

```sh
# See which processes keep accessing the disk
lsof /share/CACHEDEV1_DATA/ 2>/dev/null | awk '{print $1}' | sort | uniq -c | sort -rn | head -10

# View disk I/O activity
iostat -x 2 5
```

Components known to keep waking the disks: Download Station, Music Station, Photo Station, NTP sync, the RAID metadata daemon, Docker containers writing logs.

```sh
# Set a longer standby time with hdparm (works around the QTS GUI setting sometimes not taking effect)
# -S251 is about 5.5 hours
hdparm -S251 /dev/sda
hdparm -S251 /dev/sdb
# Note: QTS background processes may override this setting; set it again after a reboot
```

---

## 12. Safety Requirements

- Network queries: read-only, no confirmation needed
- Changing network configuration: must confirm, a wrong configuration can make the NAS unreachable
- Restarting smbd/nfsd: must confirm, it disconnects all connections
- Never run `iptables -F`
