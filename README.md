# backup.zsh

A zsh script for backing up files and directories with multiple backup strategies, scheduling via cron, and real-time save detection.

## Requirements

- zsh
- `tar` (full, incremental, differential modes)
- `rsync` (mirror mode)
- `inotifywait` from `inotify-tools` (onsave mode)
- `cron` (for scheduled backups)

## Usage

```sh
./backup.zsh -m <mode> -t <schedule> -p <source> -d <destination>
```

### Options

| Flag | Description | Required |
|------|-------------|----------|
| `-m <mode>` | Backup mode (see below) | Yes |
| `-p <path>` | Source file or directory to back up | Yes |
| `-d <path>` | Destination directory for backups | Yes |
| `-t <schedule>` | When to run (see below) | No — runs immediately if omitted |

### Backup Modes (`-m`)

| Mode | Description |
|------|-------------|
| `full` | Complete archive of the source every time |
| `incremental` | Only backs up changes since the last run. Runs a full backup first if no snapshot exists |
| `differential` | Only backs up changes since the last **full** backup. Runs a full backup first if no snapshot exists |
| `mirror` | Keeps an exact copy of the source using rsync, deletions included |

### Schedule (`-t`)

| Value | Description |
|-------|-------------|
| `hourly` | Runs at the start of every hour via cron |
| `daily` | Runs at 2:00 AM every day via cron |
| `weekly` | Runs at 2:00 AM every Sunday via cron |
| `onsave` | Watches the source and runs a backup every time a file is saved |

If `-t` is omitted, the backup runs immediately and exits.

## Examples

```sh
# One-off full backup
./backup.zsh -m full -p /home/user/documents -d /mnt/backups

# Daily incremental backup
./backup.zsh -m incremental -p /home/user/documents -d /mnt/backups -t daily

# Mirror backup on every file save
./backup.zsh -m mirror -p /home/user/project -d /mnt/backups -t onsave

# Weekly differential backup to a custom destination
./backup.zsh -m differential -p /var/www -d /mnt/backups -t weekly
```

## Output

Backups are saved to the destination directory with timestamped filenames:

```
/mnt/backups/documents_full_20240510_020000.tar.gz
/mnt/backups/documents_incremental_20240511_020000.tar.gz
/mnt/backups/documents_mirror/
```

A log file is also written to the destination directory:

```
/mnt/backups/backup.log
```

Log entries look like:
```
[2024-05-10 02:00:01] Full backup saved to: /mnt/backups/documents_full_20240510_020001.tar.gz
[2024-05-11 02:00:01] Incremental backup saved to: /mnt/backups/documents_incremental_20240511_020001.tar.gz
```

## Notes

- Incremental backups maintain a `.snar` snapshot file in the destination to track changes between runs
- Differential backups use a separate snapshot copied from the last full backup, so each differential is always relative to the last full — not the last run
- `onsave` mode runs in the foreground and does not exit — use it in a persistent session or as a service
- Scheduled backups are added to your user crontab and won't be duplicated if the same job already exists
- The destination directory is created automatically if it doesn't exist
