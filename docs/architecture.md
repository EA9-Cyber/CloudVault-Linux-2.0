# CLOUDVAULT-LINUX 2.0
## System Architecture Document

**Project Type:** Personal Project Protection System
**Platform:** Ubuntu Linux
**Primary Language:** Bash
**Version:** 2.0
**Status:** Implemented prototype; final validation in progress

---

## 1. Project Overview

CloudVault-Linux 2.0 is a Linux command-line application designed to provide an additional protection and recovery layer for software development projects.

It creates timestamped project snapshots, generates SHA-256 checksums, supports age encryption, maintains snapshot history, restores archives, and provides local backup operations.

CloudVault complements Git; it does not replace version control.

## 2. Problem Statement

Software projects contain source code, configuration, documentation, and other valuable files. Accidental deletion, corruption, or unwanted modifications can result in data loss.

Git provides version control, but a separate backup mechanism can provide another recovery path, including compressed and encrypted copies.

CloudVault addresses this requirement through Linux filesystem tools and Bash automation.

## 3. System Components

### 3.1 Command-Line Interface
Accepts user commands and dispatches them to the relevant functions in `cloudvault.sh`.

### 3.2 Snapshot Engine
Uses GNU tar and gzip to create timestamped `.tar.gz` archives of selected project directories.

### 3.3 Integrity Engine
Uses SHA-256 checksums to detect archive changes or corruption when compared against a trusted checksum file.

### 3.4 Encryption Engine
Uses `age` public-key encryption to encrypt snapshot archives. The private identity is stored separately from the project script.

### 3.5 History Manager
Lists available snapshot archives and their associated information.

### 3.6 Recovery Engine
Verifies available integrity data and extracts snapshots into a specified destination. It supports encrypted snapshot restoration through the decryption workflow.

### 3.7 Local Backup Engine
Copies available snapshot archives and checksum files to a separate destination directory, such as a mounted external drive.

### 3.8 Retention Manager
Identifies older snapshot generations. It supports a dry-run preview and requires an explicit apply option before deleting files.

### 3.9 Scheduled Automation
Uses the Linux cron service to invoke the snapshot command at configured times.

## 4. Technology Stack

- Ubuntu Linux
- Bash
- GNU tar
- gzip
- coreutils and SHA-256
- age
- cron (optional)
- Git

## 5. Data Flow

### Snapshot creation

1. The user supplies a project directory.
2. CloudVault validates the directory.
3. GNU tar creates a compressed archive.
4. The archive is stored in the snapshot directory.
5. A SHA-256 checksum file is generated.
6. The operation is recorded in the application log.

### Encryption

1. The user initializes encryption configuration.
2. CloudVault uses the configured age recipient.
3. The selected archive is encrypted.
4. The encrypted archive and its checksum are stored.

### Recovery

1. The user selects a snapshot.
2. Available checksum information is verified.
3. If encrypted, the archive is decrypted using the private identity.
4. The archive is extracted into the requested destination.

### Backup and retention

1. Local backup copies eligible snapshot archives and checksum files to a separate destination.
2. Retention identifies older snapshot generations.
3. The user reviews the dry-run deletion list.
4. Files are removed only when the explicit apply option is supplied.

### Scheduled automation

cron invokes the snapshot command according to the user's schedule.

## 6. Storage Layout

Default application data:

```text
~/.local/share/cloudvault/
├── snapshots/
│   ├── project_timestamp_pid.tar.gz
│   ├── project_timestamp_pid.tar.gz.sha256
│   ├── project_timestamp_pid.tar.gz.age
│   └── project_timestamp_pid.tar.gz.age.sha256
└── cloudvault.log
```

Encryption configuration:

```text
~/.config/cloudvault/
├── identity.txt
└── recipient.txt
```

The private identity must be protected and backed up securely.

## 7. Security Principles

- Keep private encryption credentials separate from the project source.
- Verify integrity before relying on backup archives.
- Avoid restoring over important existing data.
- Keep backup copies separate from the original project.
- Review retention output before applying deletion.

SHA-256 checksums provide integrity checking only when the reference checksum is trusted. They are not digital signatures and do not prevent an attacker from replacing both an archive and its checksum.

## 8. Scope and Limitations

CloudVault provides local snapshot creation, integrity checking, encryption, restoration, local backup, retention management, and cron-based scheduling.

It is a personal project protection utility. It is not a full enterprise backup platform, ransomware detector, or replacement for Git.

Selective file-level recovery, authenticated audit records, and advanced remote-storage management are not claimed as implemented features.

## 9. Development Status

Implemented prototype capabilities:

- Bash command-line interface
- Timestamped compressed snapshots
- Snapshot history
- SHA-256 checksum generation and verification
- age encryption and decryption
- Snapshot restoration
- Local backup copying
- Retention dry-run and explicit deletion
- Cron-based scheduled snapshot execution

The prototype has undergone functional tests for snapshot creation, integrity verification, encryption/decryption, restoration, local backup, retention preview, and cron execution.

Final integration review, documentation review, and release commit remain.
