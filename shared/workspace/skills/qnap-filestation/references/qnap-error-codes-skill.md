# File Station API Status Code Reference

Below are all status codes returned by the QNAP File Station API and their meanings.

**Note**: The File Station API and the DLNA/multimedia service each have their own independent status code systems, and they must not be mixed.
- File Station main status codes (status 0-109): used for all file management operations (delete, copy, move, search, etc.)
- DLNA-specific status codes (status 1-13): used only for DMC playback control operations (dmc_play, dmc_stop, etc.)

---

## File Station Main Status Codes (File Management Operations)

| status | Enum name | Description |
|--------|--------|----------|
| 0 | UNKNOW | Unknown error |
| 1 | WFM2_SUCCESS | Success |
| 2 | WFM2_FILE_EXIST | File/folder already exists |
| 3 | WFM2_AUTH_FAIL | Authentication failed |
| 4 | WFM2_PERMISSION_DENY | Insufficient permissions, access denied |
| 5 | WFM2_FILE_NO_EXIST | File/folder does not exist |
| 6 | WFM2_EXTRACTING | File is being extracted |
| 7 | WFM2_OPEN_FILE_FAIL | File IO error, an error occurred while writing |
| 8 | WFM2_DISABLE | Web File Manager is not enabled |
| 9 | WFM2_QUOTA_ERROR | Disk quota is full |
| 10 | WFM2_NEED_CHECK | No permission to perform this operation |
| 11 | WFM2_NEED_CHECK | No permission to perform this operation |
| 12 | WFM2_ILLEGAL_NAME | Illegal name (contains illegal characters: " + = / \\ : | * ? <> ; [] % , ` ' or the special prefixes "_sn_" and "_sn_bk") |
| 13 | WFM2_EXCEED_ISO_MAX | The number of ISO shares has reached the maximum of 256; unmount an ISO share first |
| 14 | WFM2_EXCEED_SHARE_MAX | The number of shares has reached the maximum limit |
| 15 | WFM2_DEMO_SITE | Login failed |
| 16 | WFM2_RECYCLE_BIN_NOT_ENABLE | Recycle Bin is not enabled |
| 17 | WFM2_CHECK_PASSWORD_FAIL | Please enter the password |
| 18 | WFM2_DB_FAIL | Media library is not started |
| 19 | WFM2_DB_QUERY_FAIL | System is busy, please try again |
| 20 | WFM2_VIDEO_TCS_DISABLE | Invalid input, please try again |
| 21 | WFM2_DEMO_SITE | Demo site |
| 22 | WFM2_TRANSCODE_ONGOING | File is being transcoded |
| 23 | WFM2_SRC_VOLUME_ERROR | Error reading the data source, please check the data source and try again |
| 24 | WFM2_PARAMETER_ERROR | Error writing to the target destination, please check and try again |
| 25 | WFM2_DES_FILE_NO_EXIST | The target destination path does not exist, please check and try again |
| 26 | WFM2_FILE_NAME_TOO_LONG | File name too long (maximum 255 characters, English) |
| 27 | WFM2_FOLDER_ENCRYPTION | Folder is encrypted, please decrypt it first |
| 28 | WFM2_PREPARE | Task in progress, please wait |
| 29 | WFM2_NO_SUPPORT_MEDIA | Opening this format is not supported |
| 30 | WFM2_DLNA_QDMS_DISABLE | Please start DLNA Media Server first |
| 31 | WFM2_RENDER_NOT_FOUND | No available playback device found at the moment |
| 32 | WFM2_CLOUD_SERVER_ERROR | SmartLink service is busy, please try again |
| 33 | WFM2_NAME_DUP | A folder or file with this name already exists, please use another name |
| 34 | WFM2_EXCEED_SEARCH_MAX | Search results exceed 1000 entries |
| 35 | WFM2_MEMORY_ERROR | Insufficient memory, allocation error |
| 36 | WFM2_COMPRESSING | File is being compressed |
| 37 | WFM2_EXCEED_DAV_MAX | (Reserved) |
| 38 | WFM2_UMOUNT_FAIL | Unmount failed |
| 39 | WFM2_MOUNT_FAIL | Mount failed |
| 40 | WFM2_REMOTE_FOLDER_ACCOUNT_PASSWD_ERROR | Wrong account or password for the remote mount |
| 41 | WFM2_REMOTE_FOLDER_SSL_ERROR | Certificate is not trusted, SSL error |
| 42 | WFM2_REMOTE_FOLDER_REMOUNT_ERROR | Remounting the remote folder failed |
| 43 | WFM2_REMOTE_FOLDER_HOST_ERROR | Host not found, connection to the remote host failed |
| 44 | WFM2_REMOTE_FOLDER_TIMEOUT_ERROR | Connection to the remote host timed out |
| 45 | WFM2_REMOTE_FOLDER_CONF_ERROR | Connection data for the remote host is incorrect |
| 46 | WFM2_REMOTE_FOLDER_QUOTA_OR_PERMISSION_ERROR | Remote connection quota error, or no permission to write data |
| 47 | WFM2_QCLOUD_ALIAS_TOOL_ERROR | (Reserved) |
| 48 | WFM2_REMOTE_FOLDER_FTPFS_BASE_ERROR | Remote connection failed |
| 49 | WFM2_EXCEED_TREE_NODE_MAX | (Reserved) |
| 50 | WFM2_EXCEED_FILE_LIST_MAX | (Reserved) |
| 51 | WFM2_REMOTE_FOLDER_CONF_ERROR | (Reserved) |
| 52 | WFM2_AT_LEAST_ONE_FILE_ACCESS_ERR | At least one file had an access error |
| 55 | WFM2_DEST_PATH_IS_CHILD_OF_SRC | The destination is a subfolder of the source |
| 56 | WFM2_REMOTE_FOLDER_MOUNT_READ_ONLY | Remote folder sync failed |
| 57 | WFM2_SHARE_LINK_EXPIRED | Share link has expired |
| 58 | WFM2_ADD_TRANSCODE_FAIL | An error occurred while adding a video to transcoding |
| 59 | WFM2_DELETE_TRANSCODE_FAIL | An error occurred while canceling/deleting video transcoding |
| 60 | WFM2_CHARSET_CONV_FAIL | An error occurred while saving the text file encoding |
| 61 | WFM2_FILE_TOO_LARGE | The text file being opened exceeds 10M |
| 62 | WFM2_TEXT_FILE_CHANGED | The text file has been modified |
| 63 | WFM2_DELETE_FILE_FAIL | Failed to delete the file |
| 64 | WFM2_REMOTE_LOGIN_FAIL | Failed to log in to the remote QNAP NAS |
| 65 | WFM2_GEN_THUMBNAIL | Generating thumbnail |
| 66 | WFM2_EJECT_EXTERNAL_DEV_FAIL | Failed to eject the external device |
| 67 | WFM2_SEARCH_RESULT_FAIL | Search failed |
| 68 | WFM2_QCLOUD_WOPI_TOOL_ERROR | Office online editing failed |
| 69 | WFM2_NEED_2SV | Two-step verification required |
| 70 | WFM2_NO_SHARED_FOLDER_NO_VOLUME | Volume is not ready yet |
| 71 | WFM2_QHAM_RETRIEVE_FAIL | QHAM data recovery failed |
| 72 | WFM2_QHAM_DELETE_JOB_FAIL | QHAM failed to cancel the background job |
| 73 | WFM2_TIERING_ON_DEMAND_DISABLE_FAIL | Failed to enable Tiering on demand |
| 74 | WFM2_TIERING_ON_DEMAND_ENABLE_FAIL | Failed to cancel Tiering on demand |
| 75 | WFM2_QHAM_CANCEL_JOB_FAIL | QHAM failed to cancel the job |
| 76 | WFM2_DISCOVER_DETAIL_FAIL | (Reserved) |
| 77 | WFM2_CACHE_MOUNT_NOT_ENABLE | Remote mount is not yet enabled |
| 78 | WFM2_CM_GET_UPLOAD_FAILED_FILES_FAIL | (Reserved) |
| 79 | WFM2_CM_RETRY_FAILED_FILES_FAIL | Google doc conversion failed |
| 80 | WFM2_CM_RENAME_NOT_SUPPORT | The cached mount rename function is not supported |
| 81 | WFM2_GOOGLE_DOC_TRANS_FILE_TOO_LARGE | Google doc file is too large to convert |
| 82 | WFM2_GOOGLE_DOC_TRANS_FAIL | Google doc conversion failed |
| 83 | WFM2_NETWORK_ERROR | Network connection error |
| 84 | WFM2_INFILE_EXTENSION_NOT_SUPPORT | Unsupported file format for Google doc conversion |
| 85 | WFM2_EXCEED_QDFF_MAX | QDFF share mounts exceed the maximum number |
| 86 | WFM2_CLOUD_CONVERT_ERR | Third-party Cloud convert input parameter error |
| 87 | WFM2_CLOUD_CONVERT_ERR | Third-party Cloud convert failed |
| 88 | WFM2_CLOUD_CONVERT_NOT_AVALIABLE_ERR | Third-party Cloud convert server is not ready yet |
| 89 | WFM2_QDFF_MOUNT_FORMAT_ERR | QDFF mount format error |
| 90 | WFM2_CLOUD_CONVERT_API_KEY_ERR | Third-party Cloud convert api key error |
| 91 | WFM2_CLOUD_CONVERT_QUOTA_OR_TIME_LIMIT_ERR | Third-party Cloud convert has reached the user's maximum limit |
| 92 | WFM2_SRC_IS_UNDER_THE_DEST | The source file being moved is already under the same destination path |
| 93 | WFM2_SRC_EIO_ERROR | EIO error accessing the file |
| 94 | WFM2_QHAM_ENOSPACE | Insufficient storage space error accessing the remote-mounted file |
| 95 | WFM2_TIME_INVALID | Invalid time when adding a file share |
| 96 | WFM2_CAYIN_MEDIA_DISABLE | CAYIN QPKG is not installed or enabled |
| 97 | WFM2_CAYIN_MEDIA_LICENSE_DACTIVED | The server license is not yet activated when adding a file for transcoding |
| 98 | WFM2_MEDIA_THUMB_NOT_SUPPORT | An error occurred while generating the thumbnail, or the option is not supported |
| 99 | WFM2_MMC_NOT_INSTALL | Multimedia console QPKG is not installed |
| 103 | WFM2_MEDIASTREAM_ADD_ON_NOT_ENABLE | Media Streaming add on is not enabled |
| 104 | WFM2_CALCULATE_SIZE_PROCESS_NOT_FOUND | The specified background task for calculating file size was not found |
| 105 | WFM2_SHARE_LINK_DB_CREATE_ERROR | Share link DB creation error |
| 106 | WFM2_CHECK_SUM_ERROR | Check sum error |
| 107 | WFM2_UPLOAD_PARTIALLY_ERROR | Some files failed to upload |
| 108 | WFM2_OP_NEED_2SV | 2SV error in the copy/move data integrity check |
| 109 | WFM2_UPLOAD_FAILED | Upload failed |

---

## DLNA-Specific Status Codes (Multimedia Playback Control)

| status | Enum name | Description |
|--------|--------|------|
| 1 | SYSTEM_ERR | System error |
| 2 | IPC_FORMAT_ERR | IPC format error |
| 3 | PARAMTER_NOT_FOUND_ERR | Parameter does not exist |
| 4 | RENDER_NOT_EXIST_ERR | Renderer does not exist |
| 5 | CREATE_PLAYER_FAIL_ERR | Failed to create the player |
| 6 | QDMCD_NOT_EXIST_ERR | QDMCD does not exist |
| 7 | COMMAND_NOT_FOUND_ERR | Command does not exist |
| 8 | UNKNOW_PLAY_MODE_ERR | Unknown playback mode |
| 9 | RETURN_FORMAT_ERR | Return format error |
| 10 | PLAYLIST_NOT_FOUND_ERR | Playlist does not exist |
| 11 | PLAYQUEUE_DB_QUERY_ERR | Play queue DB query error |
| 12 | PLAYQUEUE_DB_ACCESS_ERR | Play queue DB access error |
| 13 | FILE_NOT_IN_DB_ERR | File not found in the DB |
