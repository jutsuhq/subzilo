# Security

## Reporting a vulnerability

Please report security problems privately through GitHub's
[private vulnerability reporting](../../security/advisories/new), not in a public issue.
Include the iOS version, the app version and steps to reproduce. You should hear back within a week.

## What the app touches

- **Network.** The only network traffic is the one-time speech model download from
  `huggingface.co`. Every file is pinned to a revision in `Subzilo/Resources/models.json`
  and checked against its SHA-256 before it is installed. There is no backend, account,
  analytics or ad SDK.
- **Your videos.** Clips are copied into the app's own container, transcribed on device and
  never uploaded. Exports go to Photos only when you tap Save, through the add-only
  Photos permission.
- **Storage.** Projects and models live in Application Support and are excluded from
  iCloud backup.
