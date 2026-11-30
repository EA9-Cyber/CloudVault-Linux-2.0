# CloudVault-Linux 2.0
### Personal Project Protection System

CloudVault-Linux is a Bash-based Linux command-line application for creating, verifying, encrypting, backing up, and restoring software project snapshots.

It provides an additional backup and recovery layer alongside Git. It does not replace version control.

## Features

- **Snapshot engine:** Creates timestamped `.tar.gz` archives of project directories.
- **Integrity verification:** Generates and checks SHA-256 checksum files.
- **Encryption:** Uses `age` public-key encryption to protect snapshot archives.
- **Recovery:** Restores project snapshots from plain or encrypted archives.
- **Snapshot history:** Lists available snapshots and their status.
- **Local backup:** Copies snapshots and available checksum files to another directory or mounted drive.
- **Retention management:** Previews old snapshot generations for removal; deletion requires explicit `--apply`.
- **Scheduled backups:** Can be automated using Linux cron.

## Technology Stack

| Technology | Purpose |
|---|---|
| Bash | CLI and automation |
| Ubuntu Linux | Operating environment |
| GNU tar | Archive creation and extraction |
| gzip | Archive compression |
| SHA-256 / sha256sum | Integrity checking |
| age | File encryption |
| cron | Scheduled execution |
| Git | Source-code version control |

## Requirements

Required:
- Ubuntu or a compatible Linux distribution
- Bash
- GNU tar
- gzip
- coreutils (`sha256sum`, `realpath`, and related utilities)
- `age`

Optional:
- `cron` for scheduled snapshots
- Git for managing the project source

On Ubuntu, install the tools with:

```bash
sudo apt update
sudo apt install bash tar gzip coreutils age git
```

For scheduled snapshots, install cron if it is not already available:

```bash
sudo apt install cron
```

## Installation

Clone or copy this repository, then enter the project directory:

```bash
cd CloudVault-Linux-2.0
chmod +x cloudvault.sh
```

Run the help command:

```bash
./cloudvault.sh help
```

## Usage

### 1. Create a snapshot

```bash
./cloudvault.sh snapshot ~/MyProject
```

Creates a timestamped compressed archive in:

```text
~/.local/share/cloudvault/snapshots/
```

A SHA-256 checksum file is generated alongside the archive.

### 2. View snapshot history

```bash
./cloudvault.sh history
```

### 3. Verify a snapshot

```bash
./cloudvault.sh verify MyProject_TIMESTAMP_PID.tar.gz
```

The command checks the archive against its associated checksum file.

### 4. Set up encryption

```bash
./cloudvault.sh setup-encryption
```

This creates an `age` identity and recipient configuration under:

```text
~/.config/cloudvault/
```

Keep the private identity file secure and maintain a separate protected copy. Without it, encrypted snapshots may not be recoverable.

### 5. Encrypt a snapshot

```bash
./cloudvault.sh encrypt MyProject_TIMESTAMP_PID.tar.gz
```

### 6. Decrypt an encrypted snapshot

```bash
./cloudvault.sh decrypt MyProject_TIMESTAMP_PID.tar.gz.age decrypted.tar.gz
```

### 7. Restore a snapshot

```bash
./cloudvault.sh restore MyProject_TIMESTAMP_PID.tar.gz ~/Recovered
```

For an encrypted snapshot, provide its `.age` filename:

```bash
./cloudvault.sh restore MyProject_TIMESTAMP_PID.tar.gz.age ~/Recovered
```

Choose a destination carefully. Do not restore over important project data without checking the destination first.

### 8. Back up snapshots to another directory

```bash
./cloudvault.sh backup /mnt/backup/CloudVault
```

The destination can be a local directory or a mounted external drive. Confirm that an external drive is actually mounted before using its mount path; otherwise, files may be copied onto the system disk.

### 9. Manage snapshot retention

Preview which snapshot generations would be removed while keeping the newest seven:

```bash
./cloudvault.sh cleanup 7
```

The default operation is a dry run. To apply the removal after reviewing the list:

```bash
./cloudvault.sh cleanup --apply 7
```


## Scheduled Backups with cron

A daily snapshot can be scheduled with a user crontab entry. Example:

```cron
0 2 * * * /bin/bash /absolute/path/to/cloudvault.sh snapshot /absolute/path/to/MyProject >> /absolute/path/to/cloudvault-cron.log 2>&1
```

Edit the current user's crontab with:

```bash
crontab -e
```

Use absolute paths in cron jobs. Confirm the cron service is installed and running, and inspect the configured log to verify executions.

## Storage Locations

| Data | Default location |
|---|---|
| Snapshot archives and checksums | `~/.local/share/cloudvault/snapshots/` |
| Application log | `~/.local/share/cloudvault/cloudvault.log` |
| Encryption identity and recipient | `~/.config/cloudvault/` |

## Security and Limitations

- Encryption uses `age`; protect the private identity file. Anyone with access to it may be able to decrypt the corresponding backups.
- SHA-256 checksums detect accidental corruption or changes when the trusted checksum file is preserved. A checksum alone is not a digital signature and does not protect against an attacker who can replace both the archive and its checksum.
- Keep backups on storage separate from the original project where possible.
- Test restoration periodically. A successful archive creation does not by itself guarantee recoverability.
- The local backup command copies files; it is not a complete off-site backup strategy by itself.
- CloudVault is a personal project protection utility, not an enterprise backup platform or a ransomware detection system.
- Git remains responsible for source-code version history and collaboration.

## Project Status

CloudVault-Linux 2.0 has implemented snapshot creation, history, checksum verification, encryption, decryption, restoration, local backup, and retention preview/removal.

Cron-based scheduled snapshot execution has been tested on Ubuntu. Final integration review and documentation are part of the release process.

## License

Add a license before redistributing this project. Until then, no open-source license is declared.
