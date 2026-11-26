---
name: qnap-security
description: QNAP NAS security hardening, ransomware (Deadbolt/QLocker) emergency response, vulnerability protection, access control best practices, and secure remote access options.
---

# QNAP Security Protection and Emergency Response

> Scope: QTS 5.x security management
> When to use: security hardening, ransomware emergencies, vulnerability response, access control

---

## 1. Basic Security Principles

```text
The biggest security threat to a QNAP NAS is exposure to the public internet.
Not exposing the NAS management ports directly to the internet = avoiding 90% of attack risk.

Three must-dos (in order):
1. Disable the router's port forwarding to the NAS (8080/443)
2. Disable myQNAPcloud's UPnP automatic port mapping
3. Use a VPN (Tailscale/WireGuard/ZeroTier) for remote access instead
```

---

## 2. Security Hardening Checklist

### 2.1 Close public exposure

```sh
# Check the UPnP configuration
/sbin/getcfg myQNAPcloud AutoRouterConfig -f /etc/config/uLinux.conf 2>/dev/null
```

**GUI steps (required):**
1. **myQNAPcloud → Auto Router Configuration → disable UPnP port forwarding**
2. **Router admin interface → delete the port forwarding rules for the NAS (8080/443)**

### 2.2 Account security

```sh
# View the current user list (read-only)
cat /etc/passwd | grep -v 'nologin\|false\|/sbin' | grep -v '^#'
```

**Account security actions (through the QTS GUI):**
- Change the default admin password (16+ characters, mixed character types)
- Enable two-factor authentication (2FA): Control Panel → Privilege → Users → administrator account
- Disable accounts that are not in use
- Configure IP Access Protection (Control Panel → Security → IP Access Protection)

### 2.3 SSH security

```sh
# Check SSH listening
ss -tlnp | grep ':22'
cat /etc/ssh/sshd_config | grep -E 'Port|PermitRoot|PasswordAuth|MaxAuth'
```

**SSH security configuration recommendations:**
- Do not enable SSH unless necessary; once enabled, switch to a non-standard port (such as 22222)
- Allow SSH connections only from specific IPs (IP Access Protection)
- Use SSH key authentication instead of password authentication (more secure)
- Do not expose the SSH port directly to the public internet

### 2.4 Minimize services

```sh
# Check the ports being listened on
ss -tlnp
ss -ulnp
```

Turn off services that are not needed (Control Panel → Network & File Services):
- Telnet not needed → turn off
- FTP not needed → turn off (use SFTP instead)
- WebDAV not needed → turn off (if there is an alternative)
- Media services (Photo Station/Music Station) not used → turn off (these services were once an entry point for Deadbolt attacks)

---

## 3. Secure Remote Access Options

**Never** expose the management ports (8080/443) or SSH (22) directly to the public internet.

**Recommended options (from most to least secure):**

```text
1. Tailscale QPKG (App Center → Communications → Tailscale)
   → Zero configuration, no port forwarding, based on WireGuard, free for personal use
   
2. QVPN WireGuard
   → Needs only one UDP port open (51820), simple to configure, best performance
   
3. ZeroTier (qnap-zerotier QPKG or Docker)
   → Authorization must be managed at my.zerotier.com, free for 25 devices
   
4. myQNAPcloud Link (relay mode, no ports opened)
   → Speed is limited by the QNAP servers, suited to infrequent access
```

---

## 4. Deadbolt Ransomware Emergency Response

### 4.1 How to recognize it

- The NAS login page has been replaced with a ransom note (demanding payment in Bitcoin)
- Files are encrypted, with the extension changed to `.deadbolt`
- QTS cannot be reached through the normal URL

### 4.2 Immediate actions (the moment you find it)

```text
The order must not be changed:
1. Disconnect the NAS from the internet (unplug the network cable or isolate it on the router)
   → Keep the LAN connected so that later steps can be carried out
2. Do not shut down (this may cut off the encryption process)
3. Take a screenshot of the ransom page
4. Check that the external backups are intact
```

### 4.3 Access QTS through an alternate URL (bypassing the ransom page)

```text
https://NAS_IP/cgi-bin/index.cgi
http://NAS_IP:8080/cgi-bin/index.cgi
```

### 4.4 If encryption is still in progress: emergency stop

```sh
# SSH into the NAS
ps -ef | grep -iE 'deadbolt|crypt|enc'
# Find the PID of the suspicious process and kill it
kill -9 <PID>
```

### 4.5 Full recovery steps when a backup exists

```text
1. Log in to QTS through the alternate URL
2. myQNAPcloud → disable UPnP port mapping
3. App Center → update all apps (especially Malware Remover)
4. Malware Remover → Scan → wait for it to finish
   You should see: "Detected and quarantined the DEADBOLT portal"
5. Restart the NAS
6. Control Panel → Firmware Update → upgrade to the latest stable version
7. Restore the data from the external backup
8. Run the security hardening checklist (redo all of it)
```

### 4.6 When there is no backup

Deadbolt uses AES-128 encryption, and **without the key the files cannot be decrypted**.

Actions that can be taken:
- Copy all the encrypted `.deadbolt` files to external storage and keep them (in case a decryption tool appears in the future)
- Contact a professional data recovery service (low success rate and high cost)
- **Paying the ransom is not recommended** (there is no guarantee of getting a valid key)

### 4.7 Post-recovery hardening (all of it must be completed)

```sh
# Verify the current state
ss -tlnp
/sbin/getcfg myQNAPcloud AutoRouterConfig -f /etc/config/uLinux.conf
```

Checklist:
- [ ] Delete all port forwarding rules for the NAS on the router
- [ ] Disable UPnP
- [ ] Change the administrator password
- [ ] Enable 2FA
- [ ] Configure IP Access Protection
- [ ] Move SSH to a non-standard port (or turn it off)
- [ ] Install and configure Tailscale/WireGuard for remote access
- [ ] Set up a 3-2-1 backup strategy

---

## 5. Security Center (QTS 5.2+)

```sh
/etc/init.d/SecurityCenter status 2>/dev/null
ls /var/log/ | grep -i security
```

**Core features:**
- Real-time monitoring of abnormal file modifications (such as bulk encryption behavior)
- Automatically triggers a protective snapshot when an anomaly is detected (giving recovery a window of time)
- Alerts on abnormal access

On QTS 5.2+ you should enable Security Center. When ransomware starts encrypting, it can trigger a protective snapshot before all the files are encrypted.

---

## 6. Known Important Vulnerabilities

| CVE | Affected scope | Severity | Mitigation |
|---|---|---|---|
| CVE-2024-6387 (regreSSHion) | OpenSSH RCE | Critical | Not affected if SSH is not exposed to the public internet |
| CVE-2024-48859 | QTS 5.1.x/5.2.x | High | Do not expose the management interface + upgrade firmware |
| CVE-2024-50402/50403 | QTS 5.1.x/5.2.x | Medium | Exploitation requires administrator privileges |
| Deadbolt family | Multiple QTS versions | Catastrophic | Do not expose to the public internet + keep firmware up to date |
| QLocker | QTS 4.x | Critical | Do not expose to the public internet + patch promptly |

**Fundamental protection:** do not expose the management interface to the public internet + keep firmware at the latest version + enable 2FA.

---

## 7. Using Malware Remover

```sh
QPKG_DIR=$(/sbin/getcfg MalwareRemover Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "Malware Remover: ${QPKG_DIR}"

# View recent scan logs
ls "${QPKG_DIR}" 2>/dev/null
```

**GUI use:** App Center → Malware Remover → Scan Now

After a ransomware attack, you must run one full scan.

---

## 8. Security Event Auditing

```sh
# Recent login records
last 2>/dev/null | head -30

# Security-related logs
grep -iE 'failed|denied|unauthorized|invalid|brute' /var/log/messages | tail -30

# Abnormal processes
ps aux | sort -k3 -rn | head -20

# Abnormal network connections (outbound connections)
ss -tnp | grep ESTABLISHED | grep -v '127.0.0.1'
netstat -tnp 2>/dev/null | grep ESTABLISHED | grep -v '127.0.0.1'

# Suspicious scheduled tasks
crontab -l 2>/dev/null
ls /etc/cron.d/ 2>/dev/null
cat /var/spool/cron/crontabs/admin 2>/dev/null
```

---

## 9. Safety Requirements

- Security status queries: read-only, no confirmation needed
- When signs of ransomware appear: **first recommend that the user disconnect the network**, then diagnose
- Password operations: forbidden; do them through the QTS GUI
- Firewall rule changes: must confirm
- `iptables -F` is forbidden
