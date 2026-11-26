---
name: qnap-entware
description: Complete guide to the Entware package manager on QNAP QTS. Covers the pros/cons decision, installation methods, 3500+ available packages, agent tool integration, and common troubleshooting. When the agent needs a tool that is not in the tools/ directory, consult this file first.
---

# Entware — The Linux Tool Ecosystem on QTS

> Scope: QTS 5.x / 4.5.x, all architectures (x86_64, aarch64, armv7)

> **Permission note:** If the user has installed the Entware plugin, commands such as `opkg` and `pip3` are allowed inside Entware (to update dependency packages and plugin packages inside Entware). **Only operations that affect the inside of the `/opt/` directory are allowed; QTS system files must not be affected.**

---

## 1. What Is Entware

Entware is a third-party package manager designed for embedded Linux (routers, NAS). It is based on OpenWrt's `opkg` and currently offers **3500+ installable packages**.

It solves the most fundamental problem on QTS, the lack of tools:

```text
QTS built-in tools (BusyBox):  stripped-down grep, sed, awk, find... limited functionality
Entware tools:                 full GNU grep, sed, awk, find + jq, python3, git, htop, etc.
```

**Comparison with the tools/ static binary approach**:

| Dimension | tools/ static binaries | Entware opkg |
|---|---|---|
| Installation | Manually curl-download single files | `opkg install <package>`, one command |
| Number of tools | Limited (someone has to compile and upload a static build) | 3500+ packages (including many tools with no static build) |
| Dependency management | Manual | opkg resolves dependencies automatically |
| Version updates | Manual | `opkg upgrade` |
| Python ecosystem | Cannot support pip packages | python3 + python3-pip, the full pip ecosystem |
| Build tools | None | gcc, make, cmake (limited support) |
| System isolation | Fully isolated (/share/) | Installed to /opt/, isolated from the QTS system |
| Official support | No dependencies to install | Requires installing the Entware QPKG first |
| Persistence across reboots | Fully persistent | The QPKG mounts /opt/ automatically on reboot |

**Conclusion**: For scenarios that need many different tools frequently, need the Python ecosystem, or need tools with dependencies between them, Entware is far better than manually downloading static binaries.

---

## 2. Pros/Cons Analysis and Decision Advice

### 2.1 Benefits (outweigh the drawbacks)

```text
✅ 3500+ tools: jq, htop, ncdu, python3, git, ffmpeg, imagemagick, nano and more
✅ pip ecosystem: after installing python3-pip, all PyPI packages are available
✅ One-command install: opkg install jq ncdu htop python3
✅ Automatic dependency resolution: no need to handle .so library files by hand
✅ Full GNU tools: complete grep, awk, sed, find with all standard options
✅ Fully isolated from the QTS system: installed to /opt/, does not pollute system directories
✅ Persists across reboots: the QPKG mechanism mounts /opt/ automatically on every boot
✅ Tools that cannot be built as static binaries: e.g. python3 pip packages, tools that need glibc
```

### 2.2 Drawbacks and Risks

```text
⚠️ Not officially supported by QNAP: problems must be taken to the Entware community/forum
⚠️ /opt directory conflicts: in rare cases other QPKGs also use /opt; adjust the load order with SortMyQPKGs
⚠️ May be disabled after a major QTS firmware upgrade: must be re-enabled manually (one command, not a reinstall)
⚠️ Cannot coexist with Optware/Qnapware (both are obsolete, usually not a problem)
⚠️ opkg upgrade occasionally causes library version conflicts (affects a few packages, very rare)
⚠️ Some packages may have compatibility issues with the Linux kernel version on QTS
```

### 2.3 Recommended Decision Flow

When the user asks whether Entware is worth installing, decide with this logic:

```text
Does any of the following apply?

① Need python3 + pip to install any PyPI package
② Need common tools such as git, jq, htop, ncdu, nano
③ Need 3 or more tools at once (downloading a static binary for each is a hassle)
④ Need the full GNU grep/awk/sed (the BusyBox versions are not enough)
⑤ High expectations for the agent's tool-calling ability

→ If any one applies: recommend installing; the benefits clearly outweigh the drawbacks

If none apply (only 1-2 tools needed):
→ Use the tools/ static binaries; Entware is not needed
```

**Suggested wording** (when explaining to the user):

> Entware is a package manager designed for embedded Linux such as QNAP, similar to apt on Ubuntu. Once installed, you can install 3500+ tools with a single command, including Python3, jq, git, htop and more, and it is fully isolated from the QTS system, so system stability is not affected. The main caveats are that it may need to be re-enabled after a major QTS upgrade (one command), and that in rare cases it conflicts with other third-party QPKGs over the /opt directory. For scenarios that need many tools, the benefits of installing Entware far outweigh the risks.

---

## 3. Pre-Installation Checks

```sh
# 1. Check whether it is already installed
/sbin/getcfg Entware Install_Path -f /etc/config/qpkg.conf 2>/dev/null
# If there is output → already installed, skip to section 5

# 2. Check for conflicts (Optware/Qnapware cannot coexist)
/sbin/getcfg Optware Install_Path -f /etc/config/qpkg.conf 2>/dev/null
/sbin/getcfg Qnapware Install_Path -f /etc/config/qpkg.conf 2>/dev/null
# If there is output → Optware/Qnapware must be uninstalled first

# 3. Check the system architecture (decides which version to install)
uname -m
# x86_64    → standard x86_64 build (most i3/i5/i7/Celeron NAS)
# aarch64   → arm64 build (e.g. TS-x33, some newer ARM NAS)
# armv7l    → armv7 build (older ARM NAS)

# 4. Check whether /opt is occupied by another QPKG
ls -la /opt/ 2>/dev/null | head -20
# If /opt already has content (not Entware), the conflict must be handled
```

---

## 4. Installation Methods

### 4.1 Method A: Manual Install via App Center (Recommended, Simplest)

```text
# Step 1: Download the Entware QPKG
Download URL: https://bin.entware.net/other/Entware_1.03std.qpkg
(or search for Entware on myqnap.org or qnapclub.eu)

# Step 2: App Center → "+" at the top right → Install Manually → select the .qpkg file
# (If prompted "signature required" → App Center settings → allow unsigned installation → install again)

# Step 3: After installation, open a new SSH session (do not use an existing session)
```

### 4.2 Method B: Install via SSH Command Line

```sh
# Download the QPKG to the NAS (replace with the URL of the latest version)
cd /share/Public
wget https://bin.entware.net/other/Entware_1.03std.qpkg

# Install
sh Entware_1.03std.qpkg

# Sign of a successful install (shown at the end of the log):
# [App Center] Installed Entware-std 1.03 in /share/CACHEDEV1_DATA/.qpkg/Entware.

# Clean up the installer
rm -f /share/Public/Entware_1.03std.qpkg
```

### 4.3 After Installation: Configure PATH (Key Step)

Entware tools are installed in `/opt/bin/` and `/opt/sbin/`; the SSH session needs to be able to find these commands.

**Open a new SSH session** (do not use the session you installed from). If opkg still cannot be found:

```sh
# Manually source the profile (takes effect immediately in the current session)
source /opt/etc/profile

# Verify
opkg --version
which opkg   # should output /opt/bin/opkg

# If you log in with a non-admin account, you also need:
echo 'source /opt/etc/profile' >> /etc/config/profile
# Takes effect automatically at the next SSH login
```

### 4.4 Verify the Installation

```sh
opkg update       # update the package list (pulled from bin.entware.net)
opkg list | wc -l # should show 3000+ lines

# Test by installing a package
opkg install jq
jq --version     # should show a version number
```

---

## 5. Entware Basic Operations

```sh
# Update the package list (like apt update)
opkg update

# Search for packages
opkg find <keyword>    # search by package name
opkg list | grep jq  # search by filtering
opkg search jq       # search which package contains jq

# View package details
opkg info jq         # version, dependencies, size, description

# Install packages
opkg install jq
opkg install jq python3 git htop ncdu   # batch install

# Uninstall packages
opkg remove jq
opkg remove --autoremove jq   # also remove dependencies that are no longer needed

# List installed packages
opkg list-installed
opkg list-installed | grep python   # filter

# Upgrade all packages (be careful)
opkg upgrade       # upgrade all installed packages (may carry dependency risk, see the notes)
opkg upgrade jq    # upgrade a single package only (safer)

# View package files
opkg files jq      # see which files jq installed
```

---

## 6. Common Tool Package List for the Agent

### 6.1 JSON Processing and API Calls

```sh
opkg install jq     # JSON processing (one of the agent's most-used tools)
opkg install curl   # HTTP requests (the Entware build has more complete SSL/TLS support)

# jq usage examples (far more powerful than the tools bundled with QTS)
echo '{"key":"value","arr":[1,2,3]}' | jq '.key'
docker inspect <container-name> | jq '.[0].State.Status'
cat config.json | jq '.providers[].name'
```

### 6.2 System Diagnostic Tools

```sh
opkg install htop      # interactive process monitor (an enhanced top)
opkg install iotop     # real-time disk I/O monitor (troubleshoot IO wait problems)
opkg install iftop     # real-time network traffic monitor (per connection)
opkg install nethogs   # network bandwidth per process (find which process is using the network)
opkg install ncdu      # interactive disk usage analysis (quickly find large files/directories)
opkg install atop      # comprehensive system resource monitor (with history)
opkg install lsof      # see files/ports opened by processes
opkg install strace    # trace process system calls (advanced debugging)

# ncdu example (replaces the du + sort combination)
ncdu /share/<share-name>   # interactive UI, browse with arrow keys, sizes at a glance
ncdu -x /share/       # -x does not cross filesystems
```

### 6.3 Text Processing (Full GNU Versions)

```sh
# BusyBox grep/awk/sed are limited; Entware provides the full GNU versions
opkg install grep      # GNU grep (supports -P PCRE regex, etc.)
opkg install gawk      # GNU awk (a superset of mawk/nawk)
opkg install sed       # GNU sed (more options)
opkg install coreutils # GNU coreutils (full ls, cat, sort, uniq, etc.)
opkg install findutils # GNU find (supports advanced options such as -printf)
opkg install diffutils # diff, cmp, patch toolset
opkg install less      # page through files (nicer than more)
opkg install nano      # simple text editor (friendlier to beginners than vi)
opkg install tree      # directory tree display

# Differences between GNU grep and BusyBox grep
grep -P '\d+\.\d+\.\d+\.\d+' /var/log/messages  # -P PCRE, not supported by BusyBox
grep --color=auto 'error' /var/log/messages      # color highlighting
```

### 6.4 Python Ecosystem (Important)

```sh
opkg install python3        # Python 3.x
opkg install python3-pip    # pip package manager
opkg install python3-openssl # SSL support (needed by many pip packages)

# Install PyPI packages with pip
pip3 install requests       # HTTP library
pip3 install paramiko       # SSH library
pip3 install pyyaml         # YAML parsing
pip3 install psutil         # system information library

# Note: packages installed by pip3 install go to /opt/lib/python3.x/site-packages/
# not /usr/lib/, fully isolated from the QTS system Python

# Python path
which python3    # /opt/bin/python3
python3 --version

# Usage examples
python3 -c "import json; print(json.loads('{\"a\":1}'))"
python3 -c "import subprocess; print(subprocess.getoutput('df -h'))"
```

### 6.5 Version Control and Development Tools

```sh
opkg install git       # Git version control
opkg install git-http  # Git HTTP support (git clone https://...)

# Git configuration
git config --global user.name "Agent"
git config --global user.email "agent@nas"

# Note: the git config file is saved in ~/.gitconfig, and ~ is on a RAM disk
# To persist it: put .gitconfig in /etc/config/ and create a symlink
cp ~/.gitconfig /etc/config/.gitconfig 2>/dev/null || true
ln -sf /etc/config/.gitconfig ~/.gitconfig
```

### 6.6 Network Tools

```sh
opkg install nmap      # network scanning
opkg install netcat    # nc network testing (nc -zv host port)
opkg install socat     # multipurpose stream relay tool
opkg install tcpdump   # packet capture (troubleshoot network problems)
opkg install wget      # Entware wget (supports more SSL options)
opkg install bind-dig  # dig DNS query tool (stronger than nslookup)

# Port connectivity test
nc -zv 192.168.1.100 445 2>&1

# DNS queries
dig qnap.com
dig @8.8.8.8 qnap.com
```

### 6.7 Media Tools

```sh
opkg install ffmpeg    # audio/video processing (if the system does not have it)
opkg install mediainfo # detailed media file information
opkg install imagemagick  # image processing (convert, identify, etc.)

# Note: the Entware ffmpeg and the ffmpeg built into QTS are two separate versions
# The Entware build may be newer, but lacks QTS's hardware acceleration support
```

### 6.8 Data Processing Tools

```sh
opkg install sqlite3    # SQLite database command-line tool
opkg install rsync      # rsync (Entware build, may be newer than the system one)
opkg install pv         # Pipe Viewer (progress bar, e.g. cat file | pv | gzip > file.gz)
opkg install progress   # show cp/mv/dd progress
opkg install unzip      # decompress
opkg install zip        # compress
opkg install p7zip      # 7zip extraction
opkg install xz-utils   # xz compression
```

### 6.9 Core Toolset the Agent Should Install in One Go

```sh
# Update the package list
opkg update

# Agent core toolset (ordered by frequency of use)
opkg install \
    jq \
    curl \
    python3 \
    python3-pip \
    nano \
    ncdu \
    htop \
    git \
    git-http \
    tree \
    less \
    grep \
    gawk \
    findutils \
    pv \
    coreutils

echo "Entware core tools installed"

# Verify the installation
jq --version && python3 --version && git --version
```

---

## 7. Using Entware Tools in Agent Scripts

### 7.1 Dynamic PATH Setup (Recommended at the Top of Scripts)

```sh
#!/bin/sh
# Check for and load Entware at the top of the script
ENTWARE_ROOT=$(/sbin/getcfg Entware Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
if [ -n "${ENTWARE_ROOT}" ] && [ -d "/opt/bin" ]; then
    export PATH="/opt/bin:/opt/sbin:${PATH}"
fi

# After that you can use jq, python3, etc. directly
echo '{"key":"value"}' | jq -r '.key'
```

### 7.2 Check Whether Entware Is Available

```sh
entware_available() {
    command -v opkg > /dev/null 2>&1 || [ -x /opt/bin/opkg ]
}

if entware_available; then
    echo "Entware is available"
    HAVE_JQ=$(command -v jq >/dev/null 2>&1 && echo true || echo false)
    HAVE_PY3=$(command -v python3 >/dev/null 2>&1 && echo true || echo false)
else
    echo "Entware is not installed, trying the tools in ${QPKG_ROOT}/tools/"
fi
```

### 7.3 Smart Tool Lookup (tools/ First, Entware Second)

```sh
# jq lookup order: tools/ → Entware → system
find_jq() {
    if [ -x "${QPKG_ROOT}/tools/jq" ]; then
        echo "${QPKG_ROOT}/tools/jq"
    elif [ -x "/opt/bin/jq" ]; then
        echo "/opt/bin/jq"
    else
        echo ""
    fi
}

JQ=$(find_jq)
if [ -z "${JQ}" ]; then
    echo "jq is not available, install Entware and then run opkg install jq"
    exit 1
fi

echo '{"a":1}' | "${JQ}" '.a'
```

---

## 8. Entware Path Structure

```text
/opt/                              ← symlink pointing to the Entware QPKG install directory
    ↓ actual path
/share/CACHEDEV1_DATA/.qpkg/Entware/   (or ZFS530_DATA/.qpkg/Entware/)
    ├── bin/          ← executables (opkg, jq, curl, python3, etc.)
    ├── sbin/         ← system-level executables
    ├── lib/          ← library files (.so)
    ├── etc/          ← configuration files
    │   ├── profile   ← environment variables (source this)
    │   ├── opkg/     ← opkg configuration
    │   └── init.d/   ← service startup scripts
    ├── var/          ← runtime data
    │   └── opkg-lists/ ← package list cache
    └── usr/          ← user-level tools
        ├── bin/      ← more executables (python3 is here)
        └── lib/      ← Python libraries, etc.
```

**Check the paths**:
```sh
# Get the Entware install path
ENTWARE_ROOT=$(/sbin/getcfg Entware Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
echo "Entware: ${ENTWARE_ROOT}"
ls /opt/bin/ | head -20      # installed tools
ls /opt/usr/bin/ | head -20  # python3 etc. are here
```

---

## 9. Common Troubleshooting

### 9.1 opkg: command not found

```sh
# Cause 1: the new SSH session has not sourced the profile
source /opt/etc/profile && opkg --version

# Cause 2: Entware was disabled by a QTS upgrade
qpkg_service enable Entware && /etc/init.d/Entware.sh start
# Then log in to SSH again

# Cause 3: the /opt symlink is broken (common after a QTS firmware upgrade)
ls -la /opt    # check whether the symlink is normal
ENTWARE_ROOT=$(/sbin/getcfg Entware Install_Path -f /etc/config/qpkg.conf 2>/dev/null)
ls -la "${ENTWARE_ROOT}"   # check whether the install directory exists
# If the install directory exists but the /opt symlink is broken, restarting the Entware service fixes it automatically
/etc/init.d/Entware.sh restart

# Cause 4: the Entware installation is incomplete (network dropped during download)
# Solution: disable and re-enable Entware in App Center, or reinstall
```

### 9.2 Entware Stops Working After a QTS Firmware Upgrade

```sh
# Symptom: after upgrading QTS, commands such as opkg and python3 are all not found
# Cause: a major QTS upgrade disables unofficial QPKGs

# Fix (one command)
qpkg_service enable Entware && /etc/init.d/Entware.sh start

# Then exit SSH and log in again
# Verify
opkg update && echo "Entware is back to normal"
```

### 9.3 /opt Directory Conflict (Permission denied or Wrong Content)

```sh
# Check the current state of /opt
ls -la /opt

# See which QPKGs are using /opt
cat /etc/config/qpkg.conf | grep -A 3 '\[' | grep -i opt

# If other QPKGs also use /opt, the load order must be adjusted
# Install SortMyQPKGs (find it in App Center or on qnapclub.eu)
# Move Entware's load order ahead of the conflicting QPKG
```

### 9.4 opkg update Connection Timeout

```sh
# Symptom: opkg update hangs or reports connection timed out
# Cause: QTS firewall or DNS problem

# Check DNS resolution
nslookup bin.entware.net || ping -c 3 bin.entware.net

# Check whether the Entware server is reachable
curl -I --connect-timeout 10 https://bin.entware.net/x64-k3.2/Packages.gz 2>&1 | head -5

# If it is a DNS problem, temporarily change the DNS
echo "nameserver 8.8.8.8" >> /etc/resolv.conf
opkg update
```

### 9.5 A Package Reports a "library not found" Error After Installation

```sh
# Symptom: a newly installed package reports libXXX.so not found at runtime
# Cause: the library the package depends on changed version (a known opkg issue)

# Fix 1: reinstall the package
opkg remove <package-name> && opkg install <package-name>

# Fix 2: update all packages
opkg update && opkg upgrade

# Fix 3: manually install the missing library
opkg find *libXXX*    # find the package that provides the library
opkg install <library-package-name>
```

### 9.6 Python pip Package Installation Fails

```sh
# Confirm the pip3 location
which pip3    # /opt/bin/pip3

# SSL-related errors: install SSL support first
opkg install python3-openssl python3-cryptography

# Build-related errors (some pip packages need compiling)
opkg install python3-dev gcc make
pip3 install <package-name>

# When pip cannot find a compiler, use pure Python packages
pip3 install <package-name> --prefer-binary  # prefer prebuilt packages
```

---

## 10. Advanced opkg Usage

```sh
# List all files installed by a package
opkg files python3

# Find which package a file belongs to
opkg search /opt/bin/python3

# List all packages with available updates
opkg list-upgradable

# Upgrade only security-related packages (cautious mode)
opkg list-upgradable | grep -i ssl | awk '{print $1}' | xargs opkg upgrade

# See all versions of a package
opkg list | grep ^python3

# Pin a package version (prevent automatic upgrade)
# Add to /opt/etc/opkg.conf:
# hold <package-name>

# View Entware repository information
cat /opt/etc/opkg.conf
cat /opt/var/opkg-lists/entware | head -50

# Offline install (download the .ipk file first, then install locally)
cd /share/Public
wget https://bin.entware.net/x64-k3.2/jq_1.6-2_x86-64.ipk
opkg install ./jq_1.6-2_x86-64.ipk  # Note: the path must start with ./
```

---

## 11. Relationship Between Entware and the tools/ Directory

After Entware is installed, `${QPKG_ROOT}/tools/` is still kept; each has its own purpose:

```text
${QPKG_ROOT}/tools/   ← agent-specific tools, fully isolated, do not depend on Entware
    Suited for: a few key tools (ffprobe, rclone, etc.), keeping the agent environment independent

/opt/bin/             ← Entware tools, require the Entware QPKG to be running
    Suited for: common Linux toolchain, Python ecosystem, tools with complex dependencies
```

**Recommended priority when looking up tools**:
```sh
# 1. First look in the agent's own tools/ directory
# 2. Then use Entware's /opt/bin/
# 3. Last, use what ships with QTS (BusyBox versions, limited functionality)

TOOL=$(command -v tool_name 2>/dev/null \
    || echo "${QPKG_ROOT}/tools/tool_name" 2>/dev/null \
    || echo "/opt/bin/tool_name" 2>/dev/null)
```

---

## 12. Safety Requirements

- Installing the Entware QPKG: a gray-area operation, **the user must be informed and confirm**
- `opkg install` of a single tool: inform, then execute
- `opkg upgrade` (full upgrade): **must confirm**; it risks breaking dependencies, so upgrade package by package
- `opkg remove` to delete packages: confirm, especially when other packages depend on it
- Do not use Entware's `opkg` to replace QTS system files (e.g. do not opkg install openssh-server to replace the system SSH)
- Entware tools should be installed to `/opt/`; do not manually ln -sf them into `/usr/bin/` (they disappear after a reboot and may conflict)