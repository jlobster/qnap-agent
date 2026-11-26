---
name: qnap-media
description: Standards for analyzing audio/video files on a QNAP NAS, using ffmpeg/ffprobe, organizing media libraries, and troubleshooting Plex/Emby/Jellyfin media services.
---

# Audio/Video Media Management

> Scope: managing, analyzing, and organizing audio/video files on a QNAP NAS
> Use cases: media library maintenance, format identification, media server management, troubleshooting corrupted files

---

## 1. QNAP Built-in ffmpeg / ffprobe

### 1.1 Path detection

The ffmpeg/ffprobe path is not fixed in QTS, so detect it first:

```sh
# List of common paths, check each one
for path in \
    "/usr/local/cayin/bin/ffprobe" \
    "/usr/local/bin/ffprobe" \
    "/usr/bin/ffprobe" \
    "${QPKG_ROOT}/tools/ffprobe"; do
    if [ -x "${path}" ]; then
        echo "ffprobe found: ${path}"
        FFPROBE="${path}"
        break
    fi
done

for path in \
    "/usr/local/cayin/bin/ffmpeg" \
    "/usr/local/bin/ffmpeg" \
    "/usr/bin/ffmpeg" \
    "${QPKG_ROOT}/tools/ffmpeg"; do
    if [ -x "${path}" ]; then
        echo "ffmpeg found: ${path}"
        FFMPEG="${path}"
        break
    fi
done
```

### 1.2 When there is no built-in ffmpeg

```sh
TOOLS_DIR="${QPKG_ROOT}/tools"
mkdir -p "${TOOLS_DIR}"

# amd64 architecture (most x86 NAS)
curl -L "https://johnvansickle.com/ffmpeg/releases/ffmpeg-release-amd64-static.tar.xz" \
  -o /tmp/ffmpeg.tar.xz

tar xf /tmp/ffmpeg.tar.xz -C /tmp/
cp /tmp/ffmpeg-*-amd64-static/ffmpeg  "${TOOLS_DIR}/ffmpeg"
cp /tmp/ffmpeg-*-amd64-static/ffprobe "${TOOLS_DIR}/ffprobe"
chmod +x "${TOOLS_DIR}/ffmpeg" "${TOOLS_DIR}/ffprobe"
rm -f /tmp/ffmpeg.tar.xz

# Verify
"${TOOLS_DIR}/ffprobe" -version 2>&1 | head -1
```

**ARM architecture (such as the TS-x31 series):**
```sh
# Use the arm64 static build
curl -L "https://johnvansickle.com/ffmpeg/releases/ffmpeg-release-arm64-static.tar.xz" \
  -o /tmp/ffmpeg.tar.xz
```

---

## 2. Getting Media File Information

```sh
# Full information (JSON format)
${FFPROBE} -v quiet -print_format json \
  -show_format -show_streams "video.mkv"

# Basic format information (duration/size/bitrate)
${FFPROBE} -v error \
  -show_entries format=duration,size,bit_rate \
  -of default=noprint_wrappers=1 "video.mkv"

# Video stream information
${FFPROBE} -v error -select_streams v:0 \
  -show_entries stream=codec_name,width,height,r_frame_rate,avg_frame_rate \
  -of default=noprint_wrappers=1 "video.mkv"

# Audio stream information
${FFPROBE} -v error -select_streams a \
  -show_entries stream=codec_name,channels,sample_rate,bit_rate \
  -of default=noprint_wrappers=1 "video.mkv"

# Subtitle stream information
${FFPROBE} -v error -select_streams s \
  -show_entries stream=index,codec_name,tags=language \
  -of default=noprint_wrappers=1 "video.mkv"

# One-line summary (good for batch display)
${FFPROBE} -v error \
  -show_entries format=duration,size \
  -show_entries stream=codec_name,width,height \
  -of compact "video.mkv"
```

---

## 3. Common Media Format Quick Reference

| Format | Extension | Container | Common codecs |
|---|---|---|---|
| MKV | `.mkv` | Matroska | H.264/H.265/AV1, multiple audio tracks, multiple subtitles |
| MP4 | `.mp4` | MPEG-4 | H.264/H.265, widest compatibility |
| AVI | `.avi` | AVI | DivX/XviD, old format, does not support multiple subtitles |
| MOV | `.mov` | QuickTime | Apple native format |
| WMV | `.wmv` | Windows Media | Windows native |
| TS/MTS | `.ts/.mts` | MPEG-TS | Recording and broadcast stream format |
| HEVC/H.265 | `.mkv/.mp4` | - | High compression ratio, needs hardware decoding support |
| AV1 | `.mkv/.mp4` | - | Next-generation codec, higher compression |
| FLAC | `.flac` | - | Lossless audio |
| AAC | `.aac/.m4a` | - | Mainstream lossy audio |

---

## 4. Media Library Statistics and Organization

```sh
MEDIA_DIR="/share/media"

# Count files by format
find "${MEDIA_DIR}" -type f \( \
    -iname "*.mkv" -o -iname "*.mp4" -o -iname "*.avi" \
    -o -iname "*.mov" -o -iname "*.wmv" -o -iname "*.ts" \
    -o -iname "*.flac" -o -iname "*.mp3" -o -iname "*.aac" \
  \) 2>/dev/null | \
  awk -F. '{print tolower($NF)}' | sort | uniq -c | sort -rn

# Total space used
du -sh "${MEDIA_DIR}"

# Size of each subdirectory
du -sh "${MEDIA_DIR}"/*/  2>/dev/null | sort -rh | head -20

# Find suspected low-quality files (videos under 500MB)
find "${MEDIA_DIR}" -type f \( -iname "*.mkv" -o -iname "*.mp4" \) \
  -size -500M 2>/dev/null | head -20

# Find very large files (over 30GB)
find "${MEDIA_DIR}" -type f -size +30G 2>/dev/null
```

---

## 5. Media Server Management

### 5.1 Plex Media Server

```sh
# Check how Plex is installed (QPKG or Docker)
QPKG_NAME="PlexMediaServer"
QPKG_ROOT=$(/sbin/getcfg ${QPKG_NAME} Install_Path -f /etc/config/qpkg.conf)

if [ -n "${QPKG_ROOT}" ]; then
    echo "Plex QPKG install path: ${QPKG_ROOT}"
    ls "${QPKG_ROOT}"
    ls "${QPKG_ROOT}"/*.sh 2>/dev/null
else
    echo "Plex is not installed as a QPKG, checking Docker..."
    docker ps | grep -i plex
fi

# Plex running via Docker
docker ps | grep -i plex
docker logs plex 2>/dev/null | tail -30

# Plex port (default 32400)
ss -tlnp | grep :32400
```

**Notes on Plex on QNAP:**
```text
- Plex hardware transcoding requires a Plex Pass subscription
- QNAP x86 NAS generally support Intel Quick Sync hardware transcoding
- ARM NAS generally do not support Plex hardware transcoding
- The Plex library database files are large; put them on an SSD or a fast volume
- To fix Plex not finding media files: check that the Docker volume mount paths are correct
```

### 5.2 Emby

```sh
docker ps | grep -iE 'emby'
docker logs emby 2>/dev/null | tail -30
ss -tlnp | grep :8096

# Check Emby mount paths
docker inspect emby 2>/dev/null | grep -A 30 '"Mounts"'
```

### 5.3 Jellyfin

```sh
docker ps | grep -iE 'jellyfin'
docker logs jellyfin 2>/dev/null | tail -30
ss -tlnp | grep :8096

# Jellyfin config path (inside the container)
docker exec jellyfin ls /config 2>/dev/null
```

**Plex vs Emby vs Jellyfin selection guide:**
| | Plex | Emby | Jellyfin |
|---|---|---|---|
| Cost | Free + paid (Plex Pass) | Free + paid (Premiere) | Completely free and open source |
| Hardware transcoding | Needs Plex Pass | Needs Premiere | Free support |
| Interface | Most polished | Second | Full-featured |
| Performance | Higher (needs a network relay) | Medium | Lowest (lightweight) |

### 5.4 DLNA service

```sh
/etc/init.d/dlna status 2>/dev/null || \
    ps aux | grep -i dlna | grep -v grep

ss -ulnp | grep :1900  # DLNA discovery port
ss -tlnp | grep :8200  # Common DLNA HTTP port
```

---

## 6. Subtitle File Management

```sh
MOVIES_DIR="/share/movies"

# Find videos missing subtitles
find "${MOVIES_DIR}" -name "*.mkv" 2>/dev/null | while read video; do
    base="${video%.*}"
    if ! ls "${base}".srt "${base}".ass "${base}".sub "${base}".ssa \
         2>/dev/null | grep -q .; then
        echo "Missing subtitles: $(basename "${video}")"
    fi
done | head -30

# Find subtitle files
find "${MOVIES_DIR}" -name "*.srt" -o -name "*.ass" -o -name "*.sub" 2>/dev/null | head -20

# Check for embedded subtitles in MKV
find "${MOVIES_DIR}" -name "*.mkv" 2>/dev/null | while read f; do
    subtitle_count=$(${FFPROBE} -v error -select_streams s \
        -show_entries stream=index -of csv=p=0 "${f}" 2>/dev/null | wc -l)
    [ "${subtitle_count}" -gt 0 ] && echo "Has embedded subtitles: $(basename "${f}")"
done | head -20
```

---

## 7. Common ffmpeg Operations

```sh
# Lossless remux (mkv → mp4, no transcoding, fast)
${FFMPEG} -i input.mkv -c copy output.mp4

# Extract audio
${FFMPEG} -i input.mkv -vn -acodec copy output.aac

# Extract subtitles
${FFMPEG} -i input.mkv -map 0:s:0 output.srt

# Generate a screenshot (at 60 seconds)
${FFMPEG} -i input.mkv -ss 00:01:00 -vframes 1 thumbnail.jpg

# H.264 transcode (general compatibility)
${FFMPEG} -i input.mkv -c:v libx264 -crf 23 -preset medium -c:a aac output.mp4

# H.265 transcode (smaller files)
${FFMPEG} -i input.mkv -c:v libx265 -crf 28 -c:a copy output.mp4

# Batch transcode (use with caution, uses a lot of CPU)
find /share/videos/ -name "*.avi" 2>/dev/null | while read f; do
    output="${f%.avi}.mp4"
    echo "Transcoding: $(basename "${f}") → $(basename "${output}")"
    ${FFMPEG} -i "${f}" -c:v libx264 -crf 23 -c:a aac "${output}"
done
```

**Tell the user before transcoding:**
- Transcoding uses a lot of CPU (and may affect other NAS functions)
- It takes a long time (4K video can take hours)
- Output files use extra storage space
- Run it during low-usage periods (late at night)

---

## 8. Detecting Corrupted Files

```sh
# Quick check (only checks whether the file header/tail is readable)
check_video_quick() {
    local file="$1"
    ${FFPROBE} -v error "${file}" > /dev/null 2>&1
    if [ $? -eq 0 ]; then
        echo "OK: $(basename "${file}")"
    else
        echo "ERROR: $(basename "${file}")"
    fi
}

MOVIES_DIR="/share/movies"
find "${MOVIES_DIR}" -name "*.mkv" 2>/dev/null | while read f; do
    check_video_quick "${f}"
done

# Full decode check (slower but more accurate)
${FFMPEG} -v error -i input.mkv -f null - 2>&1 | head -20
```

---

## 9. Safety Requirements

- Querying media information: read-only, no confirmation needed
- Confirm before batch moves, renames, or transcodes
- State the output directory and overwrite behavior up front
- Before starting a transcode task, tell the user the CPU/time/space impact
- Do not install tools into system directories (/usr/bin and so on)
