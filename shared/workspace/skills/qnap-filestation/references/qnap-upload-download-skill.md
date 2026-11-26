# File Station Reference 02 — Upload and Download

> Base API URL: `http://IP:8080/cgi-bin/filemanager/utilRequest.cgi`

---

## 1. Standard File Upload (upload)

> Upload a single file using an HTTP multipart POST.

### Request
```bash
POST http://IP:8080/cgi-bin/filemanager/utilRequest.cgi?func=upload&sid=${sid}

Content-Type: multipart/form-data

Form fields:
  type         = "standard"
  overwrite    = ${0/1}        # 0=skip; 1=overwrite
  dest_path    = ${destination_directory_path}  # Example: /share/homes/admin
  file         = ${file_binary_content}
```

### Response
```json
{
  "status": 1,
  "datas": [
    {
      "file": "document.pdf",
      "exist": 0,           // 0=newly uploaded; 1=already existed (overwritten)
      "size": 204800
    }
  ]
}
```

### Python example
```python
import requests

def upload_file(host, sid, local_path, dest_path, overwrite=False):
    """Upload a file to QNAP"""
    url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    params = {'func': 'upload', 'sid': sid}
    
    with open(local_path, 'rb') as f:
        files = {'file': (local_path.split('/')[-1], f, 'application/octet-stream')}
        data = {
            'type': 'standard',
            'overwrite': '1' if overwrite else '0',
            'dest_path': dest_path,
        }
        resp = requests.post(url, params=params, files=files, data=data)
    
    return resp.json()
```

---

## 2. Chunked Upload

> Suited to large files; the file is transferred in multiple chunks and supports resuming interrupted uploads.

### Step 1: Get an upload token (get_upload_id)
```bash
GET ?func=get_upload_id
  &sid=${sid}
  &filename=${filename}
  &filesize=${total_file_bytes}
  &upload_path=${destination_directory_path}
  &overwrite=${0/1}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "upload_id": "abc123def456",    // Upload session ID
    "chunk_size": 10485760          // Suggested chunk size (bytes, usually 10MB)
  }
}
```

### Step 2: Upload chunks (upload_chunk)
```bash
POST ?func=upload_chunk&sid=${sid}

Content-Type: multipart/form-data

Form fields:
  upload_id       = ${upload_id}
  chunk_index     = ${current_chunk_index, starting from 0}
  total_chunks    = ${total_chunks}
  file            = ${binary_content_of_current_chunk}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "upload_id": "abc123def456",
    "chunk_index": 2,
    "received": 3
  }
}
```

### Step 3: Confirm completion (finish_upload)
```bash
GET ?func=finish_upload
  &sid=${sid}
  &upload_id=${upload_id}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "path": "/share/homes/admin/bigfile.zip",
    "size": 104857600
  }
}
```

### Chunked upload Python example
```python
import requests
import math

def chunked_upload(host, sid, local_path, dest_path, overwrite=False):
    """Upload a large file in chunks"""
    base_url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    filename = local_path.split('/')[-1]
    filesize = os.path.getsize(local_path)
    
    # Step 1: get upload_id
    resp = requests.get(base_url, params={
        'func': 'get_upload_id', 'sid': sid,
        'filename': filename, 'filesize': filesize,
        'upload_path': dest_path, 'overwrite': '1' if overwrite else '0',
    })
    data = resp.json()
    upload_id = data['datas']['upload_id']
    chunk_size = data['datas'].get('chunk_size', 10 * 1024 * 1024)
    total_chunks = math.ceil(filesize / chunk_size)
    
    # Step 2: upload chunk by chunk
    with open(local_path, 'rb') as f:
        for i in range(total_chunks):
            chunk = f.read(chunk_size)
            files = {'file': (f'chunk_{i}', chunk, 'application/octet-stream')}
            data = {
                'upload_id': upload_id,
                'chunk_index': str(i),
                'total_chunks': str(total_chunks),
            }
            requests.post(f"{base_url}?func=upload_chunk&sid={sid}",
                         files=files, data=data)
            print(f"Upload progress: {i+1}/{total_chunks}")
    
    # Step 3: confirm completion
    resp = requests.get(base_url, params={
        'func': 'finish_upload', 'sid': sid, 'upload_id': upload_id
    })
    return resp.json()
```

---

## 3. File Download (download)

### Method 1: Direct download (URL)
```bash
GET http://IP:8080/cgi-bin/filemanager/utilRequest.cgi
  ?func=download
  &sid=${sid}
  &isfolder=${0/1}       # 0=file; 1=folder (automatically packed as zip)
  &source_total=${count}
  &source_path=${path}
  &source_path1=${path2}
```

> This API returns the file's binary content directly (a file stream), suited to triggering a download in a browser or receiving it as a stream with requests.

### Method 2: Get a download link ID (get_download_link)
```bash
GET ?func=get_download_link
  &sid=${sid}
  &source_total=${count}
  &source_path=${path}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "link_id": "dl_abc123",
    "url": "http://IP:8080/cgi-bin/filemanager/utilDownload.cgi?link_id=dl_abc123"
  }
}
```

### Check download status (get_download_status)
```bash
GET ?func=get_download_status
  &sid=${sid}
  &link_id=${link_id}
```

**Response**
```json
{
  "status": 1,
  "datas": {
    "link_id": "dl_abc123",
    "dl_status": "ready",     // preparing / ready / error
    "size": 204800,
    "url": "http://..."
  }
}
```

### Download Python example (streaming a large file)
```python
import requests

def download_file(host, sid, remote_path, local_save_path):
    """Download a file from QNAP to local"""
    url = f"http://{host}:8080/cgi-bin/filemanager/utilRequest.cgi"
    params = {
        'func': 'download',
        'sid': sid,
        'isfolder': 0,
        'source_total': 1,
        'source_path': remote_path,
    }
    
    with requests.get(url, params=params, stream=True) as resp:
        resp.raise_for_status()
        with open(local_save_path, 'wb') as f:
            for chunk in resp.iter_content(chunk_size=8192):
                f.write(chunk)
    
    print(f"Download complete: {local_save_path}")
```

---

## 4. Image Thumbnail (thumbnail)

### Request
```bash
GET http://IP:8080/cgi-bin/filemanager/utilRequest.cgi
  ?func=thumbnail
  &sid=${sid}
  &path=${full_image_path}
  &size=${size_spec}       # small / medium / large / xlarge / original
  &type=1               # 1=synchronous (returns the image directly); 2=asynchronous
```

**Size specifications**

| Value | Size |
|----|------|
| `small` | 80×80 |
| `medium` | 160×160 |
| `large` | 320×320 |
| `xlarge` | 640×640 |
| `original` | Original size |

> Response: returns the JPEG/PNG image as a binary stream.

---

## 5. Video Thumbnail (video_thumbnail)

### Request
```bash
GET ?func=video_thumbnail
  &sid=${sid}
  &path=${full_video_path}
  &time=${seconds}          # Which second of the video to capture, default 0
  &size=${size_spec}
```

---

## 6. PDF Thumbnail (pdf_thumbnail)

### Request
```bash
GET ?func=pdf_thumbnail
  &sid=${sid}
  &path=${full_PDF_path}
  &page=${page_number, starting from 1}
  &size=${size_spec}
```

---

## 7. Media Info (media_info)

> Get detailed metadata for a media file (audio/video duration, resolution, codec, etc.).

### Request
```bash
GET ?func=media_info
  &sid=${sid}
  &path=${media_file_path}
```

### Response
```json
{
  "status": 1,
  "datas": {
    "duration": 3600,           // Duration (seconds)
    "width": 1920,
    "height": 1080,
    "video_codec": "h264",
    "audio_codec": "aac",
    "bitrate": 8000000,         // Bitrate (bps)
    "fps": 30,
    "format": "mp4"
  }
}
```

---

## 8. Extended File Properties (property)

### Request
```bash
GET ?func=property
  &sid=${sid}
  &path=${full_path}
```

### Response
```json
{
  "status": 1,
  "datas": {
    "filename": "video.mp4",
    "filesize": 1073741824,
    "ftype": "file",
    "mt": 1700000000,
    "ct": 1699000000,
    "folder_content": {
      "file_count": 0,
      "folder_count": 0,
      "total_size": 0
    },
    "media_type": "video",
    "is_shared": 1,
    "share_link": "https://..."
  }
}
```
