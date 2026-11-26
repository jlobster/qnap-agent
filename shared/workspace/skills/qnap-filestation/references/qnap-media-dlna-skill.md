# File Station Reference 08 — Media Library, DLNA, Transcoding and Text Editor

> Base API URL: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`

---

## 1. Media Library Management (Media Library)

### 1. Scan the media library (scan_media_library)

> Trigger a media library scan to update the media index.

```bash
GET ?func=scan_media_library
  &sid=${sid}
  &type=${0/1/2}    # 0=all; 1=photos; 2=videos; 3=music
```

### Response
```json
{ "status": 1 }
```

### 2. Get media library scan status (get_media_library_status)

```bash
GET ?func=get_media_library_status
  &sid=${sid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "scan_status": "idle",      // idle / scanning / error
    "last_scan_time": 1700000000,
    "total_photos": 12345,
    "total_videos": 678,
    "total_music": 9012
  }
}
```

### 3. Add a media folder (add_media_folder)

```bash
GET ?func=add_media_folder
  &sid=${sid}
  &path=${folder_path}
  &type=${1/2/3}    # 1=photos; 2=videos; 3=music
```

### 4. Remove a media folder (remove_media_folder)

```bash
GET ?func=remove_media_folder
  &sid=${sid}
  &path=${folder_path}
  &type=${1/2/3}
```

---

## 2. DLNA Management

### 1. Get DLNA status (get_dlna_status)

```bash
GET ?func=get_dlna_status
  &sid=${sid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "enabled": 1,                     // 1=DLNA service enabled
    "server_name": "QNAP-NAS",
    "port": 8200,
    "media_folders": [
      { "path": "/share/homes/admin/Music", "type": "music" },
      { "path": "/share/homes/admin/Videos", "type": "video" }
    ]
  }
}
```

### 2. Enable/disable DLNA (set_dlna_status)

```bash
GET ?func=set_dlna_status
  &sid=${sid}
  &enabled=${0/1}
  &server_name=${server_name}
```

### 3. Refresh DLNA content (refresh_dlna)

```bash
GET ?func=refresh_dlna
  &sid=${sid}
```

---

## 3. Video Transcoding (Media Library Transcode)

### 1. Create a transcoding task (create_transcode)

```bash
GET ?func=create_transcode
  &sid=${sid}
  &source_path=${full_video_path}
  &dest_path=${output_directory}
  &format=${output_format}
  &resolution=${resolution}
  &bitrate=${bitrate_kbps}
  &audio_codec=${audio_codec}
```

**Output format (format)**

| Value | Description |
|----|------|
| `mp4` | MP4 (H.264/AAC) |
| `mkv` | MKV |
| `webm` | WebM (VP8/Vorbis) |

**Resolution (resolution)**

| Value | Description |
|----|------|
| `360p` | 640×360 |
| `480p` | 854×480 |
| `720p` | 1280×720 (HD) |
| `1080p` | 1920×1080 (Full HD) |
| `original` | Keep the original resolution |

### Response (asynchronous)
```json
{
  "status": 1,
  "task_id": "transcode_abc123"
}
```

### 2. Check transcoding progress (get_transcode_status)

```bash
GET ?func=get_transcode_status
  &sid=${sid}
  &task_id=${task_id}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "task_id": "transcode_abc123",
    "progress": 45,
    "status": "running",          // queued / running / finish / error
    "source_path": "/share/.../video.mkv",
    "dest_path": "/share/.../video_720p.mp4",
    "elapsed_seconds": 120,
    "estimated_seconds": 146
  }
}
```

### 3. Cancel transcoding (cancel_transcode)

```bash
GET ?func=cancel_transcode
  &sid=${sid}
  &task_id=${task_id}
```

### 4. List transcoding tasks (list_transcode)

```bash
GET ?func=list_transcode
  &sid=${sid}
  &status=${all/running/finish/error}
  &start=0
  &limit=50
```

---

## 4. Text Editor

### 1. Read a text file (read_text_file)

```bash
GET ?func=read_text_file
  &sid=${sid}
  &path=${full_text_file_path}
  &encoding=${character_encoding}    # UTF-8 (default) / UTF-16 / GBK / BIG5 / ISO-8859-1
  &start_line=1           # Line to start reading from (for pagination)
  &line_count=200         # Number of lines to read
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "content": "File content...",
    "encoding": "UTF-8",
    "total_lines": 500,
    "start_line": 1,
    "end_line": 200
  }
}
```

### 2. Write a text file (write_text_file)

```bash
POST ?func=write_text_file
  &sid=${sid}
  &path=${full_text_file_path}
  &encoding=${character_encoding}

POST Body:
  content=${file_content}
  mode=${write/append}     # write=overwrite; append=append
```

**Response**
```json
{ "status": 1 }
```

### 3. Create a new text file (create_text_file)

```bash
POST ?func=create_text_file
  &sid=${sid}
  &path=${destination_directory}
  &filename=${filename}
  &encoding=${character_encoding}

POST Body:
  content=${initial_content}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "path": "/share/homes/admin/note.txt"
  }
}
```

### 4. Get supported character encodings (get_text_encoding)

```bash
GET ?func=get_text_encoding
  &sid=${sid}
  &path=${file_path}      # Automatically detects the file's encoding
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "detected_encoding": "UTF-8",
    "supported_encodings": ["UTF-8", "UTF-16", "GBK", "BIG5", "ISO-8859-1"]
  }
}
```

---

## 5. Python Media and Text Examples

```python
def read_log_file(host, sid, log_path, last_n_lines=100):
    """Read the last N lines of a log file"""
    base_url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    
    # First get the total line count
    resp = requests.get(base_url, params={
        'func': 'read_text_file', 'sid': sid, 'path': log_path,
        'start_line': 1, 'line_count': 1
    })
    total_lines = resp.json().get('datas', {}).get('total_lines', 0)
    
    # Read the last N lines
    start = max(1, total_lines - last_n_lines + 1)
    resp = requests.get(base_url, params={
        'func': 'read_text_file', 'sid': sid, 'path': log_path,
        'start_line': start, 'line_count': last_n_lines
    })
    return resp.json().get('datas', {}).get('content', '')


def append_to_log(host, sid, log_path, message):
    """Append content to a log file"""
    base_url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    resp = requests.post(
        f"{base_url}?func=write_text_file&sid={sid}&path={log_path}",
        data={'content': message + '\n', 'mode': 'append'}
    )
    return resp.json()
```
