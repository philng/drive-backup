# Working on this repo

- **The repo is public.** Never commit anything secret or identifying: tokens,
  OAuth client IDs or secrets, project IDs, Drive folder names of real hosts,
  host or network names, email addresses. Use placeholders like `<host>`.
  `scripts/check_public_safe.py` is the guard; extend it rather than weaken it.
- `mise run check` must pass (public-safety guard, lint, offline tests). Tests
  never talk to Google or Bitwarden: `tests/fakebin/rclone` stands in for Drive.
- drive-backup is one Python file, standard library only (Python 3.9+). It
  needs rclone and bws-kit at run time; install.sh pins rclone.
- **Existing backups must stay readable.** Don't change the crypt settings
  (password and salt run through `rclone obscure`, file name encryption off,
  `.bin` suffix) or the secret names without a migration in the README.
- Keep PRIVACY.md true: if the app's scope or what it does with the data
  changes, update it in the same PR.
- Releases: bump `VERSION` in `drive-backup`, then the owner pushes the tag
  `vX.Y.Z`. Consumers pin a version and the archive's SHA-256: never move a tag.
- CI stays least-privilege: `permissions: contents: read` (only the release
  job may write), no secrets, third-party actions pinned to full commit SHAs.
