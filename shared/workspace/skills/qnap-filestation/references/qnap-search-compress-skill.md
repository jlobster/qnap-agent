# File Station Reference 07 — Advanced File Search, Compression and Extraction

> Base API URL: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`

---

## 1. Advanced File Search

### 1. Start a search (search)

```bash
GET ?func=search
  &sid=${sid}
  &source_path=${search_start_path}     # Example: /share/homes
  &search_type=${search_type}
  &pattern=${keyword}               # Filename keyword (supports * wildcard)
  &start=0
  &limit=100
  &sort=filename
  &order=ASC
  &recursive=${0/1}               # 1=recurse into subdirectories
  &file_type=${file_type_filter}
  &size_from=${min_bytes}
  &size_to=${max_bytes}
  &date_from=${start_date YYYY-MM-DD}
  &date_to=${end_date YYYY-MM-DD}
```

**Search type (search_type)**

| Value | Description |
|----|------|
| `0` | Search by filename (default) |
| `1` | Full-text search (requires the full-text search package to be installed) |
| `2` | Search by tag |

**File type filter (file_type)**

| Value | Description |
|----|------|
| `0` | All |
| `1` | Documents (doc/pdf/xls/ppt, etc.) |
| `2` | Images (jpg/png/gif, etc.) |
| `3` | Videos (mp4/avi/mkv, etc.) |
| `4` | Music (mp3/flac/aac, etc.) |
| `5` | Archives (zip/rar/7z, etc.) |

### Response (asynchronous)
```json
{
  "status": 1,
  "pid": "77001"
}
```

### Get search results (get_search_status)
```bash
GET ?func=get_search_status
  &sid=${sid}
  &pid=${pid}
  &start=0
  &limit=100
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "pid": "77001",
    "status": "finish",          // searching / finish
    "total": 23,
    "results": [
      {
        "filename": "report_2024.pdf",
        "ftype": "file",
        "filesize": 204800,
        "mt": 1700000000,
        "path": "/share/homes/admin/reports/report_2024.pdf"
      }
    ]
  }
}
```

### Cancel a search (cancel_search)
```bash
GET ?func=cancel_search
  &sid=${sid}
  &pid=${pid}
```

### Python search example
```python
import requests, time

def search_files(host, sid, root_path, pattern, file_type=0):
    """Search for files"""
    base_url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    
    # Start the search
    resp = requests.get(base_url, params={
        'func': 'search',
        'sid': sid,
        'source_path': root_path,
        'pattern': pattern,
        'file_type': file_type,
        'recursive': 1,
        'limit': 200,
    })
    pid = resp.json().get('pid')
    
    # Wait for completion
    for _ in range(30):
        time.sleep(1)
        resp = requests.get(base_url, params={
            'func': 'get_search_status', 'sid': sid, 'pid': pid, 'limit': 200
        })
        data = resp.json().get('datas', {})
        if data.get('status') == 'finish':
            return data.get('results', [])
    
    return []

# Example: search all PDF files
results = search_files('192.168.1.100', 'my_sid', '/share/homes', '*.pdf', file_type=1)
for r in results:
    print(f"  {r['path']} ({r['filesize']} bytes)")
```

---

## 2. Compress Files (Compress)

### 1. Create a compression task (compress)

```bash
GET ?func=compress
  &sid=${sid}
  &source_total=${count}
  &source_path=${source_path}          # Path without index (single)
  &source_path1=${second_path}
  &dest_path=${destination_directory}
  &dest_name=${archive_filename}       # Including extension, e.g. archive.zip
  &type=${compression_format}
  &level=${compression_level}
  &password=${archive_password}           # Optional
  &encrypt_type=${encryption_type}
```

**Compression format (type)**

| Value | Description |
|----|------|
| `zip` | ZIP format |
| `tar` | TAR format |
| `tgz` | TAR.GZ format |
| `7z` | 7-Zip format (supports encryption) |

**Compression level (level)**

| Value | Description |
|----|------|
| `0` | Archive only, no compression |
| `1` | Fastest (low compression ratio) |
| `5` | Normal (default) |
| `9` | Best compression (slow) |

**Encryption type (encrypt_type, valid for 7z only)**

| Value | Description |
|----|------|
| `0` | No encryption |
| `1` | AES-128 |
| `2` | AES-256 |

### Response (asynchronous)
```json
{
  "status": 1,
  "pid": "88001"
}
```

### Check compression progress (get_compress_status)
```bash
GET ?func=get_compress_status
  &sid=${sid}
  &pid=${pid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "pid": "88001",
    "progress": 75,
    "status": "running",        // running / finish / error
    "dest_path": "/share/homes/admin/archive.zip",
    "current_file": "video.mp4"
  }
}
```

### Cancel compression (cancel_compress)
```bash
GET ?func=cancel_compress
  &sid=${sid}
  &pid=${pid}
```

---

## 3. Extract Files (Extract)

### 1. List archive contents (list_extract)

```bash
GET ?func=list_extract
  &sid=${sid}
  &path=${full_archive_path}
  &password=${extract_password}      # If password-protected
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "total": 15,
    "files": [
      {
        "filename": "document.pdf",
        "ftype": "file",
        "filesize": 204800,
        "compressed_size": 180000,
        "compression_ratio": 0.88,
        "mt": 1700000000,
        "path": "docs/document.pdf"   // Relative path inside the archive
      }
    ]
  }
}
```

### 2. Run the extraction (extract)

```bash
GET ?func=extract
  &sid=${sid}
  &path=${full_archive_path}
  &dest_path=${extract_destination_directory}
  &password=${extract_password}
  &overwrite=${0/1}               # 0=skip; 1=overwrite
  &selected_path=${files_to_extract} # Optional, extract only some files (relative paths)
  &create_sub_folder=${0/1}       # 1=automatically create a same-name subfolder in the destination directory
```

### Response (asynchronous)
```json
{
  "status": 1,
  "pid": "99001"
}
```

### Check extraction progress (get_extract_status)
```bash
GET ?func=get_extract_status
  &sid=${sid}
  &pid=${pid}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "pid": "99001",
    "progress": 50,
    "status": "running",
    "current_file": "large_video.mp4",
    "total_count": 15,
    "finish_count": 7
  }
}
```

### Cancel extraction (cancel_extract)
```bash
GET ?func=cancel_extract
  &sid=${sid}
  &pid=${pid}
```

---

## 4. Rotate an Image (rotate_image)

### Request
```bash
GET ?func=rotate_image
  &sid=${sid}
  &path=${full_image_path}
  &angle=${rotation_angle}      # 90 / 180 / 270
  &overwrite=${0/1}      # 1=overwrite the original; 0=save as a new file
  &dest_path=${save_as_destination} # Required when overwrite=0
```

### Response
```json
{
  "status": 1,
  "datas": {
    "path": "/share/homes/admin/photo_rotated.jpg"
  }
}
```
