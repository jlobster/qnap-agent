#!/bin/sh
########################################
# safe-rm.sh - QNAP Agent safe delete tool
# Version: 3.3
#
# Changelog:
#   v3.3 Empty directory cleanup: delete .@__thumb first, then rmdir every empty directory level by level, leaving no empty parent directories
#   v3.2 Directory merge logic: when the Recycle Bin already has a directory with the same name, compare the directory structures and rename conflicting files automatically
#   v3.1 Safe directory delete: if a directory with the same name exists in the Recycle Bin, report an error and exit (original logic)
#        ↓ the actual requirement changed to the merge logic of v3.2
#   v3.0 Directory support: move an entire directory to the Recycle Bin directly
#   v2.x File renaming: the [n] version number mechanism avoids overwriting
#
# Usage:
#   safe-rm.sh [-r] [-f] <file> [file2 ...]      Delete (into the Recycle Bin)
#   safe-rm.sh --list   [<share-name>|all]        List Recycle Bin contents
#   safe-rm.sh --size   [<share-name>|all]        Show Recycle Bin space usage
#   safe-rm.sh --restore <exact-recycle-path>     Restore a file
#              [--overwrite|--rename]              Conflict handling (passed in after the agent confirms)
#   safe-rm.sh -h
#
# ────────────────────────────────────────
# Directory structure
# ────────────────────────────────────────
#
#   /share/.qpkg/qnap-agent/        ← AGENT_HOME (QPKG root directory)
#   ├── picoclaw                    ← binary
#   ├── picoclaw-launcher           ← binary
#   ├── workspace/                  ← PICOCLAW_DIR
#   │   └── tools/
#   │       └── safe-rm.sh          ← this script
#   └── tmp/
#       └── @Recycle/               ← local Recycle Bin (LOCAL_RECYCLE)
#
# ────────────────────────────────────────
# How a shared folder is identified
# ────────────────────────────────────────
# Every QNAP shared folder has a symlink under /share/<name>.
# Whether /share/<dir-name> exists as a symlink decides whether a path is in a shared folder.
#
# Has a symlink → shared folder → goes to <share-root>/@Recycle/
# No symlink     → system directory → goes to /share/.qpkg/qnap-agent/tmp/@Recycle/
#
# ────────────────────────────────────────
# --restore design principles
# ────────────────────────────────────────
# · Only accepts an exact path inside @Recycle (including the [x] suffix)
# · Restores the original path automatically from the directory structure
# · If the target already exists: report an error and exit without overwriting, unless --overwrite or --rename is passed explicitly
# · All version choices and conflict decisions are made by the agent; the script is not interactive
#
########################################

if [ -z "$PICOCLAW_DIR" ]; then
    PICOCLAW_DIR=$(cd "$(dirname "$0")/.." 2>/dev/null && pwd)
fi

AGENT_HOME=$(dirname "$PICOCLAW_DIR")        # qnap-agent/
LOCAL_RECYCLE="${AGENT_HOME}/tmp/@Recycle"   # qnap-agent/tmp/@Recycle

RECYCLED_COUNT=0
ERROR_COUNT=0

log_info()  { printf '[safe-rm] %s\n'     "$1"; }
log_error() { printf '[safe-rm] ERROR %s\n' "$1" >&2; }

usage() {
    cat << 'USAGE'
Usage:
  Delete (into the Recycle Bin):
    safe-rm.sh [-r] [-f] <file-or-directory> [...]

  View the Recycle Bin:
    safe-rm.sh --list  [<share-name>|all]      List files and sizes
    safe-rm.sh --size  [<share-name>|all]      Show only the space usage summary

  Restore a file (single file; the exact Recycle Bin path is required):
    safe-rm.sh --restore <exact-path-inside-@Recycle>
    safe-rm.sh --restore <path> --overwrite  Overwrite if the target already exists
    safe-rm.sh --restore <path> --rename      Rename to keep both if the target already exists

  Options:
    -r, -R       Recursive (non-shared paths only)
    -f           Force mode (do not report an error for missing files)
    -h           Help
USAGE
    exit 0
}

# ══════════════════════════════════════════════
# Helper functions
# ══════════════════════════════════════════════

abs_path_of() {
    local f="$1"
    local res=""
    if [ -d "$f" ]; then
        res=$(cd "$f" 2>/dev/null && pwd)
    else
        local d
        d=$(dirname "$f")
        local b
        b=$(basename "$f")
        local d_abs
        d_abs=$(cd "$d" 2>/dev/null && pwd)
        if [ -n "$d_abs" ]; then
            res="${d_abs}/${b}"
        fi
    fi
    if [ -z "$res" ]; then
        echo "ERROR_INVALID_PATH"
    else
        echo "$res"
    fi
}

human_size() {
    local bytes="$1"
    if [ "$bytes" -ge 1073741824 ] 2>/dev/null; then
        LC_NUMERIC=C awk "BEGIN{printf \"%.1fGB\", $bytes/1073741824}"
    elif [ "$bytes" -ge 1048576 ] 2>/dev/null; then
        LC_NUMERIC=C awk "BEGIN{printf \"%.1fMB\", $bytes/1048576}"
    elif [ "$bytes" -ge 1024 ] 2>/dev/null; then
        LC_NUMERIC=C awk "BEGIN{printf \"%.1fKB\", $bytes/1024}"
    else
        echo "${bytes}B"
    fi
}

dir_bytes() {
    find "$1" -type f -print0 2>/dev/null | \
        xargs -0 -r stat -c '%s' 2>/dev/null | \
        awk '{s+=$1} END{print s+0}'
}

file_mtime() {
    stat -c '%y' "$1" 2>/dev/null | cut -c1-16
}

strip_version() {
    echo "$1" | sed 's/\[[0-9]*\]$//'
}

# ══════════════════════════════════════════════
# Shared folder detection
# ══════════════════════════════════════════════

find_share_root() {
    local abs="$1"
    local candidate name
    case "$abs" in
        /share/CACHEDEV*_DATA/*/*)
            # The path may be a physical path (/share/CACHEDEV2_DATA/HAMRAH/...)
            # or a path already resolved by readlink -f (/share/CACHEDEV2_DATA/HAMRAH/...)
            # Check whether the second-level directory name is a symlink to determine the shared folder
            candidate=$(echo "$abs" | sed 's|\(/share/CACHEDEV[^/]*_DATA/[^/]*\)/.*|\1|')
            name=$(basename "$candidate")
            if [ -L "/share/$name" ]; then
                echo "$candidate"
            else
                echo ""
            fi
            ;;
        /share/*/*)
            # Supports paths accessed directly through the symlink name, e.g. /share/HAMRAH/...
            # The symlink may point to a relative path (e.g. CACHEDEV2_DATA/HAMRAH) or an absolute path
            # readlink -f resolves the symlink to the full path, from which the share root must be extracted
            local first_part real_path share_name
            first_part=$(echo "$abs" | sed 's|\(/share/[^/]*\)/.*|\1|')
            if [ -L "$first_part" ]; then
                real_path=$(readlink -f "$first_part" 2>/dev/null)
                # Extract the share root (/share/<name>) from real_path
                # real_path may be /share/CACHEDEV2_DATA/HAMRAH or the relative path CACHEDEV2_DATA/HAMRAH
                share_name=$(basename "$first_part")
                # Build the share root path in standard form
                if echo "$real_path" | grep -q '^/share/'; then
                    # Absolute path: extract the /share/<name> part
                    echo "$real_path" | sed "s|\(/share/$share_name\).*|\1|"
                else
                    # Relative path: assemble /share/<name>
                    echo "/share/$share_name"
                fi
            else
                echo ""
            fi
            ;;
        *)
            echo ""
            ;;
    esac
}

list_all_shares() {
    for link in /share/*; do
        [ -L "$link" ] || continue
        local real
        real=$(readlink -f "$link" 2>/dev/null)
        [ -d "$real" ] && echo "$real"
    done
}

resolve_share_name() {
    local name="$1"
    if [ -L "/share/$name" ]; then
        readlink -f "/share/$name" 2>/dev/null
    else
        echo ""
    fi
}

# ══════════════════════════════════════════════
# Subcommand implementations
# ══════════════════════════════════════════════

cmd_list() {
    local target="$1"
    local share_list=""

    if [ -z "$target" ] || [ "$target" = "all" ]; then
        share_list=$(list_all_shares)
    else
        local resolved
        resolved=$(resolve_share_name "$target")
        if [ -z "$resolved" ]; then
            log_error "Shared folder not found: $target"
            exit 1
        fi
        share_list="$resolved"
    fi

    echo "$share_list" | while IFS= read -r share_path; do
        [ -z "$share_path" ] && continue
        local share_name
        share_name=$(basename "$share_path")
        local recycle_dir="${share_path}/@Recycle"

        [ -d "$recycle_dir" ] || continue

        local files
        files=$(find "$recycle_dir" -type f 2>/dev/null | sort)
        [ -z "$files" ] && continue

        printf '\n[Shared folder: %s]\n' "$share_name"
        printf '%-60s %10s  %16s  %s\n' "Recycle Bin path (relative)" "Size" "Modified" "Original name"
        printf '%s\n' "----------------------------------------------------------------------------------------------------------------------------"

        echo "$files" | while IFS= read -r fpath; do
            [ -z "$fpath" ] && continue
            local rel_path="${fpath#$recycle_dir/}"
            local fname
            fname=$(basename "$fpath")
            local original_name
            original_name=$(strip_version "$fname")
            local fsize
            fsize=$(stat -c '%s' "$fpath" 2>/dev/null || echo 0)
            local mtime
            mtime=$(file_mtime "$fpath")
            local display_size
            display_size=$(human_size "$fsize")

            printf '%-60s %10s  %16s  %s\n' \
                "$rel_path" \
                "$display_size" \
                "$mtime" \
                "$original_name"
        done

        local total_bytes
        total_bytes=$(dir_bytes "$recycle_dir")
        local total_files
        total_files=$(find "$recycle_dir" -type f 2>/dev/null | wc -l)
        printf '\n  Subtotal: %d files, %s\n' "$total_files" "$(human_size "$total_bytes")"
    done

    if [ -z "$target" ] || [ "$target" = "all" ]; then
        if [ -d "$LOCAL_RECYCLE" ]; then
            local lfiles
            lfiles=$(find "$LOCAL_RECYCLE" -type f 2>/dev/null | wc -l)
            if [ "$lfiles" -gt 0 ]; then
                printf '\n[Local Recycle Bin: %s]\n' "$LOCAL_RECYCLE"
                find "$LOCAL_RECYCLE" -type f 2>/dev/null | sort | while IFS= read -r fpath; do
                    local rel="${fpath#$LOCAL_RECYCLE}"
                    local fsize
                    fsize=$(stat -c '%s' "$fpath" 2>/dev/null || echo 0)
                    local mtime
                    mtime=$(file_mtime "$fpath")
                    printf '  %-55s %10s  %16s\n' "$rel" "$(human_size "$fsize")" "$mtime"
                done
                local lbytes
                lbytes=$(dir_bytes "$LOCAL_RECYCLE")
                printf '\n  Subtotal: %d files, %s\n' "$lfiles" "$(human_size "$lbytes")"
            fi
        fi
    fi
}

cmd_size() {
    local target="$1"
    local share_list=""

    if [ -z "$target" ] || [ "$target" = "all" ]; then
        share_list=$(list_all_shares)
    else
        local resolved
        resolved=$(resolve_share_name "$target")
        if [ -z "$resolved" ]; then
            log_error "Shared folder not found: $target"
            exit 1
        fi
        share_list="$resolved"
    fi

    echo "$share_list" | while IFS= read -r share_path; do
        [ -z "$share_path" ] && continue
        local recycle_dir="${share_path}/@Recycle"
        [ -d "$recycle_dir" ] || continue
        local share_name
        share_name=$(basename "$share_path")
        local bytes
        bytes=$(dir_bytes "$recycle_dir")
        local files
        files=$(find "$recycle_dir" -type f 2>/dev/null | wc -l)
        printf '  %-20s %d files  %s\n' "$share_name" "$files" "$(human_size "$bytes")"
    done

    if [ -z "$target" ] || [ "$target" = "all" ]; then
        if [ -d "$LOCAL_RECYCLE" ]; then
            local lbytes
            lbytes=$(dir_bytes "$LOCAL_RECYCLE")
            local lfiles
            lfiles=$(find "$LOCAL_RECYCLE" -type f 2>/dev/null | wc -l)
            [ "$lfiles" -gt 0 ] && \
                printf '  %-20s %d files  %s\n' "[Local Recycle Bin]" "$lfiles" "$(human_size "$lbytes")"
        fi
    fi
}

cmd_restore() {
    local recycle_path="$1"
    local conflict_mode="$2"

    if [ ! -f "$recycle_path" ]; then
        log_error "Path does not exist or is not a file: $recycle_path"
        exit 1
    fi

    case "$recycle_path" in
        *"/@Recycle/"*)  ;;
        "${LOCAL_RECYCLE}"*) ;;
        *)
            log_error "Path is not inside a Recycle Bin directory: $recycle_path"
            exit 1
            ;;
    esac

    local dest_path=""
    local original_filename=""
    local recycle_filename
    recycle_filename=$(basename "$recycle_path")
    original_filename=$(strip_version "$recycle_filename")

    case "$recycle_path" in
        *"/@Recycle/"*)
            local share_root
            share_root=$(echo "$recycle_path" | sed 's|\(.*\)/@Recycle/.*|\1|')
            local rel_under_recycle
            rel_under_recycle=$(echo "$recycle_path" | sed 's|.*/@Recycle/||')
            local rel_dir
            rel_dir=$(dirname "$rel_under_recycle")

            # On delete, the full symlink path is stored (e.g. share/Public/dir/file.txt),
            # so on restore the share/<share-name>/ prefix must be stripped to avoid nested paths.
            # Example: share/Public/docs/file.txt → docs/file.txt
            local raw_dir="$rel_dir"
            case "$raw_dir" in
                share/*/*)
                    # Strip the share/<share_name>/ prefix
                    raw_dir=$(echo "$raw_dir" | sed 's|^share/[^/]*/||')
                    ;;
                share/*)
                    # If it is share/<name> itself (a file in the root directory)
                    raw_dir="."
                    ;;
            esac

            if [ "$raw_dir" = "." ]; then
                dest_path="${share_root}/${original_filename}"
            else
                dest_path="${share_root}/${raw_dir}/${original_filename}"
            fi
            ;;
        "$LOCAL_RECYCLE"*)
            local stripped="${recycle_path#$LOCAL_RECYCLE}"
            dest_path="$stripped"
            original_filename=$(basename "$stripped")
            ;;
    esac

    local dest_dir
    dest_dir=$(dirname "$dest_path")

    log_info "Recycle Bin path : $recycle_path"
    log_info "Restore target  : $dest_path"

    if [ -e "$dest_path" ]; then
        case "$conflict_mode" in
            overwrite)
                log_info "Target already exists, overwriting (--overwrite)"
                ;;
            rename)
                local n=1
                local new_dest
                while true; do
                    local base ext name_only
                    name_only=$(basename "$original_filename")
                    ext="${name_only##*.}"
                    base="${name_only%.*}"
                    if [ "$ext" = "$name_only" ]; then
                        new_dest="${dest_dir}/${name_only}_restored${n}"
                    else
                        new_dest="${dest_dir}/${base}_restored${n}.${ext}"
                    fi
                    [ ! -e "$new_dest" ] && break
                    n=$((n + 1))
                done
                dest_path="$new_dest"
                log_info "Target already exists, restoring as: $dest_path (--rename)"
                ;;
            *)
                log_error "A file already exists at the target path: $dest_path"
                log_error "Choose a conflict handling option and call again:"
                log_error "  --overwrite  overwrite the existing file"
                log_error "  --rename     keep the existing file; the restored file is renamed automatically"
                exit 2
                ;;
        esac
    fi

    if [ ! -d "$dest_dir" ]; then
        mkdir -p "$dest_dir" 2>/dev/null || {
            log_error "Cannot create the target directory: $dest_dir"
            exit 1
        }
        log_info "Target directory did not exist, created: $dest_dir"
    fi

    if mv "$recycle_path" "$dest_path" 2>/dev/null; then
        log_info "Restore succeeded: $dest_path"
        local recycle_sub_dir
        recycle_sub_dir=$(dirname "$recycle_path")
        rmdir "$recycle_sub_dir" 2>/dev/null || true
    else
        log_error "Restore failed (insufficient permissions?): $recycle_path → $dest_path"
        exit 1
    fi
}

# ══════════════════════════════════════════════
# Core delete logic
# ══════════════════════════════════════════════

get_recycle_name() {
    local dir="$1" name="$2" n=1
    [ ! -e "${dir}/${name}" ] && { echo "$name"; return; }
    while true; do
        local c="${name}[${n}]"
        [ ! -e "${dir}/${c}" ] && { echo "$c"; return; }
        n=$((n + 1))
    done
}

# ══════════════════════════════════════════════
# Merge a directory into the Recycle Bin (called when a directory with the same name already exists)
# Compare the two directory trees; files with the same name are renamed in the Recycle Bin before being moved in
# ══════════════════════════════════════════════

merge_dirs_to_recycle() {
    local src_dir="$1"          # original directory path
    local recycle_dir="$2"      # path of the same-named directory in the Recycle Bin
    local share_root="$3"       # shared folder root path
    local filename
    filename=$(basename "$src_dir")

    # Recursively walk every file/directory in the original directory
    find "$src_dir" -print0 2>/dev/null | while IFS= read -r -d '' item; do
        local rel_path="${item#$src_dir}"   # relative path (including the leading /)
        local abs_dest="${recycle_dir}${rel_path}"
        local abs_dest_dir
        abs_dest_dir=$(dirname "$abs_dest")

        if [ -d "$item" ]; then
            # Subdirectory: create the matching subdirectory structure directly in the same-named Recycle Bin directory
            mkdir -p "$abs_dest" 2>/dev/null
        else
            # File: make sure the parent directory exists
            mkdir -p "$abs_dest_dir" 2>/dev/null

            if [ -f "$abs_dest" ]; then
                # The Recycle Bin already has a file with the same name → rename it before moving in ([1], [2]...)
                local base dest_name
                base=$(basename "$item")
                dest_name=$(get_recycle_name "$abs_dest_dir" "$base")
                log_info "  Renamed → ${dest_name} (same name already exists)"
                if mv "$item" "${abs_dest_dir}/${dest_name}" 2>/dev/null; then
                    RECYCLED_COUNT=$((RECYCLED_COUNT+1))
                else
                    log_error "Move failed: $item"
                    ERROR_COUNT=$((ERROR_COUNT+1))
                fi
            else
                # No file with the same name in the Recycle Bin → move directly
                if mv "$item" "$abs_dest" 2>/dev/null; then
                    RECYCLED_COUNT=$((RECYCLED_COUNT+1))
                else
                    log_error "Move failed: $item"
                    ERROR_COUNT=$((ERROR_COUNT+1))
                fi
            fi
        fi
    done

    # ── Clean up empty subdirectories in the source directory (delete level by level, innermost first) ────────────────
    # Step 1: delete all .@__thumb (QNAP thumbnail cache directories)
    find "$src_dir" -name ".@__thumb" -type d 2>/dev/null | while IFS= read -r td; do
        rmdir "$td" 2>/dev/null && log_info "  Cleaned thumbnail cache: $td"
    done

    # Step 2: delete all empty directories level by level, innermost first
    find "$src_dir" -depth -type d 2>/dev/null | while IFS= read -r empty_dir; do
        rmdir "$empty_dir" 2>/dev/null && log_info "  Cleaned empty directory: $empty_dir"
    done

    # Step 3: try to delete the source directory itself
    if rmdir "$src_dir" 2>/dev/null; then
        log_info "→ @Recycle: $filename (directory merge)"
        RECYCLED_COUNT=$((RECYCLED_COUNT+1))
    else
        log_info "  Directory still has remaining content, kept: $src_dir"
    fi
}

move_share_file() {
    local target="$1"
    local abs share_root filename recycle_dir recycle_name

    if [ ! -e "$target" ]; then
        [ "$FORCE" -eq 1 ] && return 0
        log_error "File does not exist: $target"; ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi

    if [ -d "$target" ]; then
        # Directory: if a same-named directory already exists, walk it, compare same-named files and rename them before moving in
        abs=$(abs_path_of "$target")
        if [ "$abs" = "ERROR_INVALID_PATH" ] || [ -z "$abs" ]; then
            log_error "Cannot resolve the absolute path of the directory: $target"
            ERROR_COUNT=$((ERROR_COUNT+1)); return 1
        fi

        share_root=$(find_share_root "$abs")
        if [ -z "$share_root" ]; then
            log_error "Cannot locate the owning shared folder (path: $abs)"
            ERROR_COUNT=$((ERROR_COUNT+1)); return 1
        fi
        filename=$(basename "$abs")
        recycle_target="${share_root}/@Recycle/${filename}"

        if [ -e "$recycle_target" ]; then
            # Same-named directory already exists → compare structures, rename same-named files, then move them in
            log_info "The Recycle Bin already has a directory with the same name, comparing and merging: $filename"
            merge_dirs_to_recycle "$abs" "$recycle_target" "$share_root"
            return
        fi

        if mv "$abs" "${share_root}/@Recycle/${filename}" 2>/dev/null; then
            log_info "→ @Recycle: $abs (directory)"
            RECYCLED_COUNT=$((RECYCLED_COUNT+1))
        else
            log_error "Move directory failed (insufficient permissions?): $abs"
            ERROR_COUNT=$((ERROR_COUNT+1)); return 1
        fi
        return
    fi

    abs=$(abs_path_of "$target")
    if [ "$abs" = "ERROR_INVALID_PATH" ]; then
        log_error "Cannot resolve the absolute path of the target: $target"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi

    share_root=$(find_share_root "$abs")
    if [ -z "$share_root" ] || [ "$abs" = "$share_root" ]; then
        log_error "Invalid path or it is a shared root directory: $abs"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi

    case "$abs" in
        "${share_root}/@Recycle"*)
            log_error "Refusing to operate on a Recycle Bin directory: $abs"; ERROR_COUNT=$((ERROR_COUNT+1)); return 1 ;;
    esac

    filename=$(basename "$abs")
    
    local parent_dir
    parent_dir=$(dirname "$abs")
    
    if [ "$parent_dir" = "$share_root" ]; then
        recycle_dir="${share_root}/@Recycle"
    else
        local rel_dir="${parent_dir#$share_root/}"
        recycle_dir="${share_root}/@Recycle/${rel_dir}"
    fi

    mkdir -p "$recycle_dir" 2>/dev/null || {
        log_error "Cannot create the Recycle Bin directory: $recycle_dir"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    }

    recycle_name=$(get_recycle_name "$recycle_dir" "$filename")

    if mv "$abs" "${recycle_dir}/${recycle_name}" 2>/dev/null; then
        log_info "→ @Recycle: $abs"
        [ "$recycle_name" != "$filename" ] && log_info "  (renamed → ${recycle_name} to avoid overwriting)"
        RECYCLED_COUNT=$((RECYCLED_COUNT+1))
    else
        log_error "Move failed (insufficient permissions?): $abs"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi
}

move_local_file() {
    local target="$1"
    local abs dest_dir dest_path

    if [ ! -e "$target" ]; then
        [ "$FORCE" -eq 1 ] && return 0
        log_error "Path does not exist: $target"; ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi

    if [ -d "$target" ] && [ "$RECURSIVE" -eq 0 ]; then
        log_error "$target is a directory, use the -r option"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi

    abs=$(abs_path_of "$target")
    if [ "$abs" = "ERROR_INVALID_PATH" ] || [ -z "$abs" ]; then
        log_error "Cannot resolve the absolute path, aborting the local safe delete to prevent accidental damage"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi

    case "$abs" in
        "$LOCAL_RECYCLE"*)
            log_error "Refusing to operate on the local Recycle Bin: $abs"
            ERROR_COUNT=$((ERROR_COUNT+1)); return 1 ;;
    esac

    dest_path="${LOCAL_RECYCLE}${abs}"
    dest_dir=$(dirname "$dest_path")

    mkdir -p "$dest_dir" 2>/dev/null || {
        log_error "Cannot create the local Recycle Bin directory: $dest_dir"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    }

    if mv -f "$abs" "$dest_path" 2>/dev/null; then
        log_info "→ Local Recycle Bin: $abs"
        RECYCLED_COUNT=$((RECYCLED_COUNT+1))
    else
        log_error "Move failed (insufficient permissions?): $abs"
        ERROR_COUNT=$((ERROR_COUNT+1)); return 1
    fi
}

route_delete() {
    local target="$1"
    local abs share_root

    case "$target" in
        /share/*)
            abs=$(abs_path_of "$target")
            if [ "$abs" != "ERROR_INVALID_PATH" ]; then
                share_root=$(find_share_root "$abs")
                [ -n "$share_root" ] && { move_share_file "$target"; return; }
            fi
            ;;
    esac
    move_local_file "$target"
}

# ══════════════════════════════════════════════
# Argument parsing entry point
# ══════════════════════════════════════════════

RECURSIVE=0
FORCE=0

case "$1" in
    --list)
        shift 1
        cmd_list "${1:-all}"
        exit 0
        ;;
    --size)
        shift 1
        cmd_size "${1:-all}"
        exit 0
        ;;
    --restore)
        shift 1
        RESTORE_PATH=""
        CONFLICT_MODE=""
        while [ $# -gt 0 ]; do
            case "$1" in
                --overwrite) 
                    CONFLICT_MODE="overwrite"
                    shift 1 
                    ;;
                --rename)    
                    CONFLICT_MODE="rename"
                    shift 1 
                    ;;
                *)
                    if [ -z "$RESTORE_PATH" ]; then
                        RESTORE_PATH="$1"
                    else
                        log_error "--restore supports a single file path only"
                        exit 1
                    fi
                    shift 1
                    ;;
            esac
        done
        if [ -z "$RESTORE_PATH" ]; then
            log_error "--restore requires a file path inside the Recycle Bin"
            exit 1
        fi
        cmd_restore "$RESTORE_PATH" "$CONFLICT_MODE"
        exit $?
        ;;
    -h|--help)
        usage
        ;;
esac

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage ;;
        -r|-R)     RECURSIVE=1; shift 1 ;;
        -f)        FORCE=1; shift 1 ;;
        -rf|-rF|-Rf|-RF|-fr|-fR|-Fr|-FR) RECURSIVE=1; FORCE=1; shift 1 ;;
        --)        shift 1; break ;;
        -*)        shift 1 ;;
        *)         break ;;
    esac
done

[ $# -eq 0 ] && {
    log_error "No target path specified"
    exit 1
}

for target in "$@"; do
    route_delete "$target"
done

[ "$RECYCLED_COUNT" -gt 0 ] && log_info "Done: ${RECYCLED_COUNT} files/directories moved to the Recycle Bin"
[ "$ERROR_COUNT"    -gt 0 ] && { log_error "${ERROR_COUNT} operations failed"; exit 1; }
exit 0