#!/usr/bin/env bash

# CloudVault-Linux 2.0
# Personal Project Protection System

set -Eeuo pipefail


SNAPSHOT_DIR="$HOME/.local/share/cloudvault/snapshots"
CONFIG_DIR="$HOME/.config/cloudvault"
IDENTITY_FILE="$CONFIG_DIR/identity.txt"
RECIPIENT_FILE="$CONFIG_DIR/recipient.txt"
LOG_FILE="$HOME/.local/share/cloudvault/cloudvault.log"

mkdir -p "$SNAPSHOT_DIR" "$CONFIG_DIR" "$(dirname "$LOG_FILE")"

log_event() {
    printf '[%s] %s\n' "$(date '+%F %T')" "$*" >> "$LOG_FILE"
}

fail() {
    echo "Error: $*" >&2
    return 1
}

valid_snapshot_name() {
    [[ "$1" == "$(basename -- "$1")" &&
       "$1" == *.tar.gz* &&
       "$1" != *"/"* ]]
}

show_help() {
    cat <<'HELP'
========================================
 CloudVault-Linux 2.0
 Personal Project Protection System
========================================

Commands:

 help
 snapshot PROJECT_DIRECTORY
 history
 verify SNAPSHOT_FILENAME
 restore SNAPSHOT_FILENAME DESTINATION
 backup DESTINATION_DIRECTORY
 cleanup [KEEP_COUNT]
 cleanup --apply [KEEP_COUNT]

 setup-encryption
 encrypt SNAPSHOT_FILENAME
 decrypt ENCRYPTED_FILENAME OUTPUT_FILENAME


Examples:

 ./cloudvault.sh snapshot ~/MyProject
 ./cloudvault.sh history
 ./cloudvault.sh verify MyProject.tar.gz
 ./cloudvault.sh restore MyProject.tar.gz ~/Recovered
 ./cloudvault.sh backup /mnt/backup/CloudVault
 ./cloudvault.sh cleanup 7
 ./cloudvault.sh cleanup --apply 7
 ./cloudvault.sh setup-encryption
 ./cloudvault.sh encrypt MyProject.tar.gz

HELP
}


# ==========================================
# SNAPSHOT ENGINE
# ==========================================

create_snapshot() {
    [[ $# -eq 1 ]] || fail "Usage: snapshot PROJECT_DIRECTORY"

    local source_dir
    source_dir=$(realpath -e -- "$1") || fail "Invalid project directory"

    [[ -d "$source_dir" ]] || fail "Project is not a directory"

    local storage_real
    storage_real=$(realpath -e -- "$SNAPSHOT_DIR")

    if [[ "$source_dir" == "$storage_real" ||
          "$source_dir" == "$storage_real/"* ||
          "$storage_real" == "$source_dir/"* ]]; then
        fail "Project and snapshot storage paths overlap"
    fi

    local project_name timestamp snapshot_name
    project_name=$(basename -- "$source_dir")
    timestamp=$(date '+%Y%m%d_%H%M%S')
    snapshot_name="${project_name}_${timestamp}_$$.tar.gz"

    local archive="$SNAPSHOT_DIR/$snapshot_name"
    local temp_archive
    temp_archive=$(mktemp "$SNAPSHOT_DIR/.snapshot_XXXXXX")

    echo "Creating snapshot: $project_name"

    if ! tar -czf "$temp_archive" \
        -C "$(dirname -- "$source_dir")" -- "$project_name"; then
        rm -f -- "$temp_archive"
        fail "Archive creation failed"
    fi

    mv -- "$temp_archive" "$archive"

    local temp_checksum
    temp_checksum=$(mktemp "$SNAPSHOT_DIR/.checksum_XXXXXX")

    if ! (cd "$SNAPSHOT_DIR" &&
          sha256sum -- "$snapshot_name" > "$temp_checksum"); then
        rm -f -- "$archive" "$temp_checksum"
        fail "Checksum creation failed"
    fi

    mv -- "$temp_checksum" "$archive.sha256"

    log_event "Snapshot created: $snapshot_name"

    echo "Snapshot created successfully!"
    echo "Snapshot ID: $snapshot_name"
    echo "Location: $archive"
    echo "SHA-256 checksum generated."
}


# ==========================================
# HISTORY MANAGER
# ==========================================

list_snapshots() {
    echo "========== SNAPSHOT HISTORY =========="

    local found=0
    local archive

    while IFS= read -r -d '' archive; do
        found=1

        local name size created
        name=$(basename -- "$archive")
        size=$(du -h -- "$archive" | cut -f1)
        created=$(date -r "$archive" '+%Y-%m-%d %H:%M:%S')

        echo
        echo "Snapshot: $name"
        echo "Size:     $size"
        echo "Created:  $created"

        if [[ -f "$archive.sha256" ]]; then
            echo "Checksum: Available"
        else
            echo "Checksum: Missing"
        fi

        echo "--------------------------------------"
    done < <(
        find "$SNAPSHOT_DIR" -maxdepth 1 \
            -type f -name '*.tar.gz' -print0 | sort -z
    )

    [[ "$found" -eq 1 ]] || echo "No snapshots found."

    log_event "Snapshot history viewed"
}


# ==========================================
# INTEGRITY ENGINE
# ==========================================

verify_file() {
    local filename="$1"
    local file="$SNAPSHOT_DIR/$filename"

    [[ -f "$file" ]] || fail "Snapshot not found: $filename"
    [[ -f "$file.sha256" ]] || fail "Checksum file missing"

    echo "Verifying: $filename"

    (cd "$SNAPSHOT_DIR" && sha256sum -c -- "$filename.sha256")

    log_event "Integrity verified: $filename"
}

verify_snapshot() {
    [[ $# -eq 1 ]] || fail "Usage: verify SNAPSHOT_FILENAME"

    valid_snapshot_name "$1" || fail "Invalid snapshot filename"

    verify_file "$1"
}


# ==========================================
# ENCRYPTION SETUP
# ==========================================

setup_encryption() {
    command -v age-keygen >/dev/null 2>&1 ||
        fail "Install age first"

    if [[ -f "$IDENTITY_FILE" ]]; then
        fail "Encryption identity already exists; refusing to overwrite it"
    fi

    mkdir -p "$CONFIG_DIR"

    age-keygen -o "$IDENTITY_FILE"
    chmod 600 "$IDENTITY_FILE"

    age-keygen -y "$IDENTITY_FILE" > "$RECIPIENT_FILE"
    chmod 600 "$RECIPIENT_FILE"

    echo
    echo "Encryption identity created."
    echo "Private key: $IDENTITY_FILE"
    echo "Public recipient: $RECIPIENT_FILE"
    echo
    echo "Keep the private identity file safe."
    log_event "Encryption identity generated"
}


# ==========================================
# ENCRYPTION ENGINE
# ==========================================

encrypt_snapshot() {
    [[ $# -eq 1 ]] || fail "Usage: encrypt SNAPSHOT_FILENAME"

    command -v age >/dev/null 2>&1 || fail "Install age first"
    [[ -f "$RECIPIENT_FILE" ]] || fail "Run setup-encryption first"

    local name="$1"
    valid_snapshot_name "$name" || fail "Invalid filename"

    local source="$SNAPSHOT_DIR/$name"
    [[ -f "$source" ]] || fail "Snapshot not found"

    verify_file "$name"

    local output="$source.age"
    [[ ! -e "$output" ]] || fail "Encrypted output already exists"

    local recipient
    recipient=$(cat "$RECIPIENT_FILE")

    local temp
    temp=$(mktemp "$SNAPSHOT_DIR/.encrypted_XXXXXX")

    if ! age -r "$recipient" -o "$temp" "$source"; then
        rm -f "$temp"
        fail "Encryption failed"
    fi

    mv -- "$temp" "$output"

    (
        cd "$SNAPSHOT_DIR"
        sha256sum "$(basename -- "$output")" > "$output.sha256"
    )

    log_event "Encrypted snapshot: $(basename -- "$output")"

    echo "Encryption successful: $output"
}


# ==========================================
# DECRYPTION ENGINE
# ==========================================

decrypt_snapshot() {
    [[ $# -eq 2 ]] || fail "Usage: decrypt ENCRYPTED_FILENAME OUTPUT_FILENAME"

    command -v age >/dev/null 2>&1 || fail "Install age first"
    [[ -f "$IDENTITY_FILE" ]] || fail "Encryption identity not found"

    local name="$1"
    local output_name="$2"

    [[ "$name" == "$(basename -- "$name")" && "$name" == *.tar.gz.age ]] ||
        fail "Invalid encrypted filename"

    [[ "$output_name" == "$(basename -- "$output_name")" &&
       "$output_name" == *.tar.gz ]] ||
        fail "Output must be a .tar.gz filename"

    local source="$SNAPSHOT_DIR/$name"
    local output="$SNAPSHOT_DIR/$output_name"

    [[ -f "$source" ]] || fail "Encrypted snapshot not found"
    [[ ! -e "$output" ]] || fail "Output file already exists"

    if [[ -f "$source.sha256" ]]; then
        (cd "$SNAPSHOT_DIR" && sha256sum -c -- "$name.sha256")
    fi

    local temp
    temp=$(mktemp "$SNAPSHOT_DIR/.decrypted_XXXXXX")

    if ! age -d -i "$IDENTITY_FILE" -o "$temp" "$source"; then
        rm -f "$temp"
        fail "Decryption failed"
    fi

    mv -- "$temp" "$output"

    log_event "Decrypted snapshot: $name"

    echo "Decryption successful: $output"
}


# ==========================================
# SAFE RESTORE ENGINE
# ==========================================

restore_snapshot() {
    [[ $# -eq 2 ]] ||
        fail "Usage: restore SNAPSHOT_FILENAME DESTINATION"

    local name="$1"
    local destination="$2"

    [[ "$name" == "$(basename -- "$name")" ]] ||
        fail "Supply a filename, not a path"

    local archive="$SNAPSHOT_DIR/$name"
    local temporary_dir
    temporary_dir=$(mktemp -d "$SNAPSHOT_DIR/.restore_XXXXXX")

    [[ -f "$archive" ]] || {
        rmdir "$temporary_dir"
        fail "Snapshot not found"
    }

    local actual_archive="$archive"

    if [[ "$name" == *.age ]]; then
        command -v age >/dev/null 2>&1 || fail "Install age first"
        [[ -f "$IDENTITY_FILE" ]] || fail "Encryption identity not found"

        if [[ ! -f "$archive.sha256" ]] ||
           ! (cd "$SNAPSHOT_DIR" && sha256sum -c -- "$name.sha256"); then
            fail "Encrypted snapshot checksum missing or invalid"
        fi

        actual_archive="$temporary_dir/recovered.tar.gz"

        age -d -i "$IDENTITY_FILE" -o "$actual_archive" "$archive" ||
            fail "Decryption failed"
    else
        [[ "$name" == *.tar.gz ]] || fail "Unsupported archive format"
        verify_file "$name"
    fi

    # Reject absolute paths and parent-directory traversal.
    local entries
    entries=$(tar -tzf "$actual_archive") || fail "Invalid archive"

    while IFS= read -r entry; do
        case "$entry" in
            /*|..|../*|*/../*|*/..)
                fail "Unsafe archive path detected"
                ;;
        esac
    done <<< "$entries"

    if [[ -e "$destination" ]]; then
        [[ -d "$destination" ]] || fail "Destination is not a directory"
        [[ -z "$(find "$destination" -mindepth 1 -print -quit)" ]] ||
            fail "Destination must be empty"
    else
        mkdir -p -- "$destination"
    fi

    local destination_real
    destination_real=$(realpath -e -- "$destination")

    tar -xzf "$actual_archive" \
        -C "$destination_real" \
        --no-same-owner --no-same-permissions ||
        fail "Extraction failed"

    rm -rf -- "$temporary_dir"

    log_event "Restored snapshot: $name"

    echo "Recovery completed successfully."
    echo "Recovered location: $destination_real"
}



# ==========================================
# LOCAL AND EXTERNAL BACKUP ENGINE
# ==========================================

backup_snapshots() {
    [[ $# -eq 1 ]] || fail "Usage: backup DESTINATION_DIRECTORY"

    local destination="$1"
    local source_real destination_real

    mkdir -p -- "$destination" ||
        fail "Cannot create backup destination"

    source_real=$(realpath -e -- "$SNAPSHOT_DIR") ||
        fail "Snapshot directory not found"

    destination_real=$(realpath -e -- "$destination") ||
        fail "Invalid backup destination"

    [[ "$destination_real" != "$source_real" &&
       "$destination_real" != "$source_real/"* ]] ||
        fail "Backup destination cannot be inside snapshot storage"

    [[ "$source_real" != "$destination_real/"* ]] ||
        fail "Backup destination cannot contain snapshot storage"

    local -a archives=()

    while IFS= read -r -d '' file; do
        archives+=("$file")
    done < <(
        find "$SNAPSHOT_DIR" -maxdepth 1 -type f \
            \( -name '*.tar.gz' -o -name '*.tar.gz.age' \) \
            -print0
    )

    ((${#archives[@]} > 0)) ||
        fail "No snapshot archives found"

    local archive
    local copied=0

    for archive in "${archives[@]}"; do
        local checksum="${archive}.sha256"

        if [[ -f "$checksum" ]]; then
            (
                cd "$SNAPSHOT_DIR" &&
                sha256sum -c -- "$(basename -- "$checksum")"
            ) >/dev/null ||
                fail "Integrity check failed: $(basename -- "$archive")"

            cp -p -- "$checksum" "$destination_real/" ||
                fail "Could not copy checksum"
        fi

        cp -p -- "$archive" "$destination_real/" ||
            fail "Could not copy snapshot"

        ((copied += 1))
    done

    log_event "Backed up $copied snapshot archives to $destination_real"

    echo "Backup completed successfully."
    echo "Archives copied: $copied"
    echo "Destination: $destination_real"
}


# ==========================================
# SNAPSHOT RETENTION ENGINE
# ==========================================

cleanup_snapshots() {
    local apply=0
    local keep=7

    if [[ "${1:-}" == "--apply" ]]; then
        apply=1
        shift
    fi

    [[ $# -le 1 ]] ||
        fail "Usage: cleanup [--apply] [KEEP_COUNT]"

    keep="${1:-7}"

    [[ "$keep" =~ ^[1-9][0-9]*$ ]] ||
        fail "KEEP_COUNT must be a positive integer"

    local -a generations=()
    local record name base existing found

    while IFS= read -r -d '' record; do
        name="${record#* }"

        case "$name" in
            *.tar.gz.age)
                base="${name%.age}"
                ;;
            *.tar.gz)
                base="$name"
                ;;
            *)
                continue
                ;;
        esac

        found=0

        for existing in "${generations[@]}"; do
            if [[ "$existing" == "$base" ]]; then
                found=1
                break
            fi
        done

        if (( found == 0 )); then
            generations+=("$base")
        fi

    done < <(
        find "$SNAPSHOT_DIR" -maxdepth 1 -type f \
            \( -name '*.tar.gz' -o -name '*.tar.gz.age' \) \
            -printf '%T@ %f\0' |
            sort -z -nr
    )

    if ((${#generations[@]} == 0)); then
        echo "No snapshots found."
        return 0
    fi

    if ((${#generations[@]} <= keep)); then
        echo "No cleanup required."
        echo "Snapshot generations: ${#generations[@]}"
        echo "Retention limit: $keep"
        return 0
    fi

    echo "Snapshots selected for removal:"

    local index
    local candidate

    for ((index = keep; index < ${#generations[@]}; index++)); do
        candidate="${generations[index]}"
        echo "  $candidate"
    done

    if (( apply == 0 )); then
        echo
        echo "Dry run only. No files were deleted."
        echo "Use: cleanup --apply $keep"
        return 0
    fi

    local removed=0

    for ((index = keep; index < ${#generations[@]}; index++)); do
        candidate="${generations[index]}"

        rm -f -- \
            "$SNAPSHOT_DIR/$candidate" \
            "$SNAPSHOT_DIR/$candidate.age" \
            "$SNAPSHOT_DIR/$candidate.sha256" \
            "$SNAPSHOT_DIR/$candidate.age.sha256" ||
            fail "Could not remove snapshot: $candidate"

        log_event "Removed old snapshot generation: $candidate"
        ((removed += 1))
    done

    echo "Cleanup completed."
    echo "Snapshot generations removed: $removed"
    echo "Generations retained: $keep"
}


# ==========================================
# COMMAND DISPATCHER
# ==========================================

case "${1:-help}" in

    help|--help|-h)
        show_help
        ;;

    snapshot)
        shift
        create_snapshot "$@"
        ;;

    history)
        shift
        [[ $# -eq 0 ]] || fail "Usage: history"
        list_snapshots
        ;;

    verify)
        shift
        verify_snapshot "$@"
        ;;

    restore)
        shift
        restore_snapshot "$@"
        ;;

    setup-encryption)
        shift
        [[ $# -eq 0 ]] || fail "Usage: setup-encryption"
        setup_encryption
        ;;

    encrypt)
        shift
        encrypt_snapshot "$@"
        ;;

    decrypt)
        shift
        decrypt_snapshot "$@"
        ;;

    backup)
        shift
        backup_snapshots "$@"
        ;;

    cleanup)
        shift
        cleanup_snapshots "$@"
        ;;

    *)
        fail "Unknown command: ${1:-}"
        show_help
        exit 1
        ;;
esac
