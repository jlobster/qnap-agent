---
name: qnap-ssl
description: Complete guide to QNAP QTS SSL/TLS certificate management. Covers the core certificate paths, how stunnel works, three ways to obtain a certificate (GUI / acme.sh / qnap-letsencrypt), certificate deployment scripts, automatic renewal, and troubleshooting. Required reading for expired HTTPS certificates, certificate replacement, and failed Let's Encrypt requests.
---

# QNAP SSL/TLS Certificate Management

> Applies to: QTS 5.x / 4.5.x
> Use cases: requesting, renewing, and deploying HTTPS certificates, automatic renewal, troubleshooting expired certificates

---

## 1. Core Concepts: Understand These First

### 1.1 How QTS HTTPS works

QTS uses **stunnel** as its HTTPS proxy layer. stunnel reads the certificate file and forwards HTTPS traffic to the internal HTTP service (Qthttpd).

```text
User browser → HTTPS(443) → stunnel (reads stunnel.pem) → HTTP(8080) → QTS interface
```

The whole HTTPS configuration revolves around one file: **`/etc/stunnel/stunnel.pem`**.

### 1.2 Key certificate paths

```sh
# Main certificate file (private key + certificate chain combined; persists across reboots!)
/etc/stunnel/stunnel.pem

# Intermediate certificate (CA certificate)
/etc/stunnel/uca.pem

# The two paths above are actually symlinks (or mounts) to the persistent partition
# Real storage locations:
/mnt/HDA_ROOT/.config/stunnel/stunnel.pem
/mnt/HDA_ROOT/.config/stunnel/uca.pem

# Verify the symlink relationship
ls -la /etc/stunnel/
```

**Important:** `/etc/stunnel/stunnel.pem` **survives reboots** (it lives on the persistent partition `/mnt/HDA_ROOT`), unlike `/root/` or `/etc/ssl/`, which are wiped on reboot.

### 1.3 File format of stunnel.pem

`stunnel.pem` is a single file made by **concatenating** several PEM blocks, in a fixed order:

```text
[Private Key]
-----BEGIN RSA PRIVATE KEY-----
...
-----END RSA PRIVATE KEY-----

[Domain Certificate]
-----BEGIN CERTIFICATE-----
...
-----END CERTIFICATE-----

[Intermediate CA chain]
-----BEGIN CERTIFICATE-----
...
-----END CERTIFICATE-----
```

**Concatenation commands:**
```sh
cat domain.key signed.crt intermediate.pem > /etc/stunnel/stunnel.pem
# or (Let's Encrypt file names)
cat privkey.pem fullchain.pem > /etc/stunnel/stunnel.pem
```

---

## 2. Checking Certificate Status

```sh
# Show current certificate info (issuer, validity, domain names)
openssl x509 -noout -text -in /etc/stunnel/stunnel.pem | grep -E 'Subject:|Issuer:|Not After|DNS:'

# Show certificate validity (brief)
openssl x509 -noout -dates -in /etc/stunnel/stunnel.pem

# Check whether the certificate expires within 30 days (exit 0 = still valid, exit 1 = expires within 30 days)
openssl x509 -noout -in /etc/stunnel/stunnel.pem -checkend 2592000
echo "Exit code $?: 0 = valid for more than 30 days, 1 = about to expire or already expired"

# Check stunnel service status
/etc/init.d/stunnel.sh status 2>/dev/null
ss -tlnp | grep ':443'

# Check certificate file permissions (should be 600)
ls -la /etc/stunnel/stunnel.pem
stat /etc/stunnel/stunnel.pem
```

---

## 3. Method 1: Built-in QTS GUI (Simplest, Recommended for Beginners)

Use case: a myqnapcloud.com domain, or a custom DDNS domain on QTS 5.0+

### 3.1 Certificate for a myqnapcloud.com domain

```text
myQNAPcloud app → SSL Certificate → Let's Encrypt
→ Enter your myqnapcloud.com domain and email
→ Check "Auto renew"
→ Confirm
```

### 3.2 Certificate for a custom domain (QTS 5.0+)

```text
Control Panel → Security → SSL Certificate & Private Key → Get certificate from Let's Encrypt
→ Enter domain and email → Confirm

⚠️ Known issue: the wizard may report an error when Apache virtual hosts are enabled
Fix: Control Panel → Applications → Web Server → disable all virtual hosts first → request the certificate → re-enable them once it is issued
```

### 3.3 Upload a certificate manually

```text
Control Panel → Security → SSL Certificate & Private Key → Import Certificate
→ Upload each of: certificate (.crt/.pem), private key (.key), intermediate certificate (optional)
→ Confirm import
```

**After import, QTS merges the files into the right format and writes `/etc/stunnel/stunnel.pem` automatically. No manual steps are needed.**

---

## 4. Method 2: acme.sh (Recommended, Most Full-Featured)

acme.sh is the most widely used ACME client. It supports both HTTP-01 and DNS-01 validation. DNS-01 validation does not need port 80 to be open, so it suits a NAS that is not directly exposed to the internet.

### 4.1 Install acme.sh

```sh
# Prerequisite: Entware provides curl and socat (or use the built-in curl)
# The install path must be under /share/ (outside the RAM disk, persists across reboots)

ACME_HOME="/share/CACHEDEV1_DATA/.acme.sh"

curl https://get.acme.sh | sh -s email=your@email.com \
    --home "${ACME_HOME}"

# If curl does not support TLS, install it with Entware first
# opkg install curl socat
```

### 4.2 Request a certificate

**Option A: HTTP-01 validation (port 80 must be reachable from the internet)**

```sh
ACME_HOME="/share/CACHEDEV1_DATA/.acme.sh"

# First stop the service that occupies port 80
/etc/init.d/Qthttpd.sh stop

# Request the certificate (-d is your domain, -w is the web root directory)
"${ACME_HOME}/acme.sh" --issue \
    -d nas.yourdomain.com \
    -w /share/Web \
    --home "${ACME_HOME}"

# Restart the web service once the request is done
/etc/init.d/Qthttpd.sh start
```

**Option B: DNS-01 validation (no open port needed, recommended)**

Cloudflare as an example (acme.sh supports dozens of DNS providers):

```sh
export CF_Token="your_Cloudflare_API_Token"
export CF_Zone_ID="your_Zone_ID"  # optional

ACME_HOME="/share/CACHEDEV1_DATA/.acme.sh"
"${ACME_HOME}/acme.sh" --issue \
    -d nas.yourdomain.com \
    --dns dns_cf \
    --home "${ACME_HOME}"
```

For other DNS providers see: https://github.com/acmesh-official/acme.sh/wiki/dnsapi

### 4.3 Deployment script (writes to stunnel after a successful request)

Create the deployment script `/share/CACHEDEV1_DATA/.acme.sh/stunnel_deploy.sh`:

```sh
#!/bin/sh
# Usage: stunnel_deploy.sh <domain>
# Example: stunnel_deploy.sh nas.yourdomain.com

set -e

DOMAIN="$1"
ACME_HOME="/share/CACHEDEV1_DATA/.acme.sh"

if [ -z "${DOMAIN}" ]; then
    echo "Usage: $0 <domain>"
    exit 1
fi

CERT_DIR="${ACME_HOME}/${DOMAIN}_ecc"
[ -d "${CERT_DIR}" ] || CERT_DIR="${ACME_HOME}/${DOMAIN}"

if [ ! -d "${CERT_DIR}" ]; then
    echo "Error: certificate directory ${CERT_DIR} not found"
    exit 1
fi

echo "Deploying certificate to stunnel..."

# Back up the old certificate
cp /etc/stunnel/stunnel.pem /etc/stunnel/stunnel.pem.bak 2>/dev/null || true

# Concatenate the new certificate (private key + full chain)
cat "${CERT_DIR}/${DOMAIN}.key" \
    "${CERT_DIR}/${DOMAIN}.cer" \
    "${CERT_DIR}/ca.cer" \
    > /etc/stunnel/stunnel.pem

# Set the correct permissions
chmod 600 /etc/stunnel/stunnel.pem

# Update the intermediate certificate
cp "${CERT_DIR}/ca.cer" /etc/stunnel/uca.pem

# Restart the services so the certificate takes effect
/etc/init.d/Qthttpd.sh stop
/etc/init.d/stunnel.sh stop
/etc/init.d/stunnel.sh start
/etc/init.d/Qthttpd.sh start

echo "Certificate deployed: $(date)"
# Verify the new certificate
openssl x509 -noout -dates -in /etc/stunnel/stunnel.pem
```

```sh
chmod +x /share/CACHEDEV1_DATA/.acme.sh/stunnel_deploy.sh
```

### 4.4 Request a certificate with automatic deployment (one step)

```sh
ACME_HOME="/share/CACHEDEV1_DATA/.acme.sh"
DOMAIN="nas.yourdomain.com"

"${ACME_HOME}/acme.sh" --issue \
    -d "${DOMAIN}" \
    --dns dns_cf \
    --home "${ACME_HOME}" \
    --renew-hook "${ACME_HOME}/stunnel_deploy.sh ${DOMAIN}"

# After the first request, deploy once manually
"${ACME_HOME}/stunnel_deploy.sh" "${DOMAIN}"
```

### 4.5 Configure automatic renewal (crontab)

```sh
# Show the crontab line acme.sh suggests
/share/CACHEDEV1_DATA/.acme.sh/acme.sh --install-cronjob --home /share/CACHEDEV1_DATA/.acme.sh
# Note: acme.sh writes to the system crontab, which is lost after a reboot!

# Write to the persistent crontab manually (the correct way)
cat >> /etc/config/crontab << 'EOF'
19 0 * * * /share/CACHEDEV1_DATA/.acme.sh/acme.sh --cron --home /share/CACHEDEV1_DATA/.acme.sh > /dev/null 2>&1
EOF

crontab /etc/config/crontab
/etc/init.d/crond.sh restart
```

---

## 5. Method 3: qnap-letsencrypt (HTTP-01, Port 80 Must Be Reachable from the Internet)

For environments with a public IP and a reachable port 80. The tool automatically stops Qthttpd, completes the ACME challenge, and deploys the certificate.

### 5.1 Install

```sh
# Prerequisite: Entware is installed and provides git and python3
opkg install git git-http python3

# Install under /share/ (required; do not use RAM disk paths such as /root/)
INSTALL_DIR="/share/CACHEDEV1_DATA/qnap-letsencrypt"
mkdir -p "${INSTALL_DIR}"
cd "${INSTALL_DIR}"

# Download the CA root certificates and verify them (guards against man-in-the-middle attacks)
curl --silent --location --remote-name --insecure https://curl.haxx.se/ca/cacert.pem
# Compare against the local hash before continuing

# Configure git SSL
git config --system http.sslVerify true
git config --system http.sslCAinfo "$(pwd)/cacert.pem"

git clone https://github.com/Yannik/qnap-letsencrypt.git .
```

### 5.2 Initialize and request

```sh
cd /share/CACHEDEV1_DATA/qnap-letsencrypt

# Initialize (generates account.key and domain.key)
./init.sh

# Generate the CSR (replace with your domain)
DOMAIN="nas.yourdomain.com"
openssl req -new -sha256 \
    -key letsencrypt/keys/domain.key \
    -subj "/CN=${DOMAIN}" \
    > letsencrypt/domain.csr

# Back up the original certificate
cp /etc/stunnel/stunnel.pem /etc/stunnel/stunnel.pem.orig

# Request and deploy (automatically stops/starts Qthttpd)
./renew_certificate.sh
```

### 5.3 How the script works (for understanding)

`renew_certificate.sh` does the following:
1. Checks the existing certificate's validity and skips if more than 30 days remain
2. Automatically looks for a usable Python3 (checks Entware, QPython3, and system Python in turn)
3. Stops Qthttpd (frees port 80)
4. Starts a temporary HTTP service to handle the ACME challenge
5. Calls acme-tiny to complete validation and obtain the certificate
6. Concatenates the certificate and writes it to `/etc/stunnel/stunnel.pem`
7. Restarts stunnel and Qthttpd

### 5.4 Configure automatic renewal

```sh
# Add to the persistent crontab (checks every night at 3:30, renews automatically 30 days before expiry)
echo "30 3 * * * /share/CACHEDEV1_DATA/qnap-letsencrypt/renew_certificate.sh >> /share/CACHEDEV1_DATA/qnap-letsencrypt/renew.log 2>&1" \
    >> /etc/config/crontab

crontab /etc/config/crontab
/etc/init.d/crond.sh restart

# Verify
crontab -l | grep qnap-letsencrypt
```

---

## 6. Method 4: certbot Docker (DNS Challenge, No Public Port Needed)

Suits setups that already have Docker and a DNS provider with an API:

```sh
# Example: request a wildcard certificate using the DNS challenge
CERT_STORE="/share/CACHEDEV1_DATA/certs"
mkdir -p "${CERT_STORE}"

docker run --rm -it \
    -v "${CERT_STORE}:/etc/letsencrypt/archive" \
    certbot/certbot certonly \
    --preferred-challenges dns \
    --manual \
    -d "*.yourdomain.com"

# After the certificate is issued, concatenate it and write it to stunnel
cd "${CERT_STORE}/yourdomain.com"
cat fullchain1.pem privkey1.pem > /tmp/stunnel_new.pem
cp /etc/stunnel/stunnel.pem /etc/stunnel/stunnel.pem.bak
mv /tmp/stunnel_new.pem /etc/stunnel/stunnel.pem
chmod 600 /etc/stunnel/stunnel.pem

/etc/init.d/stunnel.sh stop && /etc/init.d/stunnel.sh start
/etc/init.d/Qthttpd.sh stop && /etc/init.d/Qthttpd.sh start
```

---

## 7. Certificate Deployment (General Steps)

However you obtained the certificate, the final deployment steps are the same:

```sh
# Step 1: Prepare the files (confirm the format is correct)
# Let's Encrypt file name mapping:
# privkey.pem   = private key
# cert.pem      = domain certificate
# chain.pem     = intermediate certificate
# fullchain.pem = cert.pem + chain.pem combined

# Step 2: Back up the existing certificate
cp /etc/stunnel/stunnel.pem /etc/stunnel/stunnel.pem.$(date +%Y%m%d)

# Step 3: Concatenate and write
cat privkey.pem fullchain.pem > /etc/stunnel/stunnel.pem
# Or concatenate the three parts separately
cat domain.key signed.crt intermediate.pem > /etc/stunnel/stunnel.pem

# Step 4: Set permissions
chmod 600 /etc/stunnel/stunnel.pem

# Step 5: Update the intermediate certificate (optional but recommended)
cp intermediate.pem /etc/stunnel/uca.pem
# or
cp chain.pem /etc/stunnel/uca.pem

# Step 6: Restart the services
/etc/init.d/stunnel.sh stop
/etc/init.d/stunnel.sh start
/etc/init.d/Qthttpd.sh stop
/etc/init.d/Qthttpd.sh start

# Step 7: Verify
openssl x509 -noout -text -in /etc/stunnel/stunnel.pem | grep -E 'Subject:|Not After|DNS:'
```

---

## 8. Troubleshooting

### 8.1 Certificate request fails (HTTP-01)

```sh
# Check whether port 80 is occupied
ss -tlnp | grep ':80'
# If Qthttpd holds it, stop it first
/etc/init.d/Qthttpd.sh stop

# Check for leftovers in the .well-known directory
ls /share/Web/.well-known/ 2>/dev/null
# If there are leftovers, delete them and retry
rm -rf /share/Web/.well-known/

# Check whether port 80 is reachable from the internet
# Run on an external device: curl http://your_IP/.well-known/test.txt
```

### 8.2 The GUI still shows "Default certificate" after deployment

```sh
# Confirm the stunnel.pem format is correct (private key first)
openssl x509 -noout -in /etc/stunnel/stunnel.pem 2>&1
# An error means the file format is wrong

# Check that the private key matches the certificate
openssl x509 -noout -modulus -in /etc/stunnel/stunnel.pem | md5sum
openssl rsa -noout -modulus -in /etc/stunnel/stunnel.pem | md5sum
# The two hashes must be identical; if not, the private key and certificate do not match

# Force-restart stunnel
/etc/init.d/stunnel.sh stop
sleep 2
/etc/init.d/stunnel.sh start
/etc/init.d/Qthttpd.sh stop
/etc/init.d/Qthttpd.sh start
```

### 8.3 HTTPS port reset to 8081

Known issue: after requesting a certificate through the GUI, the HTTPS port is sometimes changed to 8081 automatically.

```text
Control Panel → System → General Settings → System Port
→ HTTPS port: change back to 443
→ Apply
```

### 8.4 Virtual host conflicts

```text
Before requesting a certificate:
Control Panel → Applications → Web Server → Virtual Host → disable all

After the request completes:
Re-enable the virtual hosts
```

### 8.5 Python3 not found (qnap-letsencrypt)

```sh
# renew_certificate.sh checks the following paths automatically
/sbin/getcfg QPython3 Install_Path -f /etc/config/qpkg.conf
/sbin/getcfg Python3 Install_Path -f /etc/config/qpkg.conf
/sbin/getcfg Entware Install_Path -f /etc/config/qpkg.conf

# Recommended fix: install python3 through Entware
opkg install python3
```

### 8.6 Missing ca-bundle (QTS has no built-in root certificates)

QTS does not ship a complete CA root certificate bundle, so HTTPS requests fail (`SSL certificate problem`).

```sh
# Download the Mozilla CA bundle
curl --insecure -o /share/CACHEDEV1_DATA/cacert.pem https://curl.se/ca/cacert.pem

# Specify it when needed (temporary)
curl --cacert /share/CACHEDEV1_DATA/cacert.pem https://target_address

# Permanent fix through Entware
opkg install ca-certificates
```

### 8.7 Certificate path not persistent (disappears after reboot)

**Wrong:** putting certificates under `/root/`, `/etc/ssl/`, or `/tmp/`

**Right:** always put certificate files and scripts under `/share/CACHEDEV1_DATA/`

```sh
# /etc/stunnel/stunnel.pem itself is persistent (linked to /mnt/HDA_ROOT)
ls -la /etc/stunnel/  # Confirm the symlink target

# Put certificate scripts under /share/
/share/CACHEDEV1_DATA/.acme.sh/     # acme.sh install directory
/share/CACHEDEV1_DATA/certs/        # raw certificate storage
```

---

## 9. stunnel Service Management

```sh
# Status check
/etc/init.d/stunnel.sh status 2>/dev/null
ps aux | grep stunnel | grep -v grep
ss -tlnp | grep ':443'

# Stop
/etc/init.d/stunnel.sh stop

# Start
/etc/init.d/stunnel.sh start

# Restart (equivalent)
/etc/init.d/stunnel.sh stop && sleep 1 && /etc/init.d/stunnel.sh start

# stunnel configuration file location
ls /etc/stunnel/
cat /etc/stunnel/stunnel.conf 2>/dev/null
```

---

## 10. Choosing a Certificate Approach

| Scenario | Recommended approach |
|---|---|
| Using a myqnapcloud.com domain | QTS GUI (myQNAPcloud → SSL Certificate) |
| Custom domain + no technical background | QTS GUI (Control Panel → Security → SSL Certificate) |
| Custom domain + port 80 not exposed | **acme.sh + DNS-01 validation** (most recommended) |
| Custom domain + port 80 reachable from the internet | qnap-letsencrypt or acme.sh HTTP-01 |
| Internal self-signed certificate (no public trust needed) | Generate with openssl and deploy directly to stunnel.pem |
| Wildcard certificate (*.domain.com) | certbot Docker DNS-01 or acme.sh DNS-01 |

---

## 11. Safety Requirements

- Querying certificate status (openssl x509 -noout): read-only, no confirmation needed
- Modifying `/etc/stunnel/stunnel.pem`: back it up first, tell the user, and run only after confirmation
- Restarting stunnel/Qthttpd: confirmation required (it interrupts all HTTPS connections)
- Never delete `/etc/stunnel/*.pem` files
- Certificate private key (`.key`) files must have permissions set to 600 and must not be exposed externally
