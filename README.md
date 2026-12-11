# drive-backup

Encrypted backups from any of your machines, VMs or containers to your own
Google Drive, through [rclone](https://rclone.org). Contents are encrypted on
the machine before upload (rclone crypt); Google only stores ciphertext. The
keys and the Drive sign-in live in Bitwarden Secrets Manager (read through
[bws-kit](https://github.com/philng/bws-kit)), so no host keeps an
`rclone.conf` or a key on disk.

One Python file, standard library only (Python 3.9+), plus rclone and bws-kit.

## Install

On each host, as the user that runs the backups (no root):

```sh
# bws-kit first (README there), then:
curl -fsSLO https://raw.githubusercontent.com/philng/drive-backup/v0.1.0/install.sh
sh install.sh 0.1.0 --sha256 <sha256 from the release page>
```

It installs `drive-backup` and the rclone version it's tested with (1.71.2,
checked against rclone's published SHA-256) into `~/.local/bin`. Rerunning is
safe. `--no-rclone` skips rclone if you install it yourself. Pin the version
and checksum wherever you install it (a bootstrap script, Ansible).

## How it fits together

| Where | What |
|---|---|
| Bitwarden project `drive-backup` (`DRIVE_BACKUP_PROJECT` to change it) | `DRIVE_BACKUP_PASSWORD`, `DRIVE_BACKUP_SALT` (encryption), `RCLONE_CONFIG_GDRIVE_TOKEN` (Drive sign-in), optionally `RCLONE_CONFIG_GDRIVE_CLIENT_ID` and `_CLIENT_SECRET` (your own Google app) |
| Each host | `DRIVE_BACKUP_FOLDER`: its own Drive folder, e.g. `Backups/<host>`. Plus a bws-kit access token that can **read** the `drive-backup` project |
| Your own computer | Setup and sign-in (they open a browser), with a token that can **write** the project |

Every command reads the secrets with `bws-kit run -p drive-backup` and builds
two rclone remotes from them in memory: `gdrive:` (Drive) and `backup:` (crypt
over `gdrive:$DRIVE_BACKUP_FOLDER`). If the caller already put the secrets in
the environment (for example a repo running `bws-kit run -p <its project> -p
drive-backup -- …`), they're used as they are.

Give each host a machine account that can read only the `drive-backup`
project, so a container that backs up to Drive never sees your other secrets.

**Shared keys.** All hosts share one Drive sign-in and one pair of encryption
keys, so any host's Bitwarden token can read every host's backups. That's the
price of one setup for everything. To isolate a host, give it its own project
(`DRIVE_BACKUP_PROJECT=drive-backup-<host>`), run `drive-backup setup` for that
project, and grant its token only that project.

## One-time setup (on your own computer)

```sh
bws-kit login                       # a token that can write Secrets Manager
drive-backup setup                  # creates the project and keys, signs in to Drive (browser)
```

`setup` only creates what's missing and never overwrites anything. It
generates the encryption password and salt, opens a browser for the Google
sign-in (scope `drive.file`: only files drive-backup creates), runs
`drive-backup check`, and offers to copy the encryption keys into your
personal vault as a secure note (`bws-kit vault-sync`, config
`recovery-keys.json`), so you can still read the backups if the Secrets
Manager project is ever lost.

## Adding a host

1. In Secrets Manager, create a machine account for the host with **Can
   read** on the `drive-backup` project, and an access token for it.
2. On the host: install bws-kit and drive-backup, then
   ```sh
   bws-kit login                              # paste the host's token
   export DRIVE_BACKUP_FOLDER=Backups/<host>  # e.g. in ~/.profile or the service unit
   drive-backup check
   ```
3. Schedule the backup, for example with a systemd timer:
   ```ini
   # ~/.config/systemd/user/backup.service
   [Service]
   Type=oneshot
   Environment=DRIVE_BACKUP_FOLDER=Backups/<host>
   ExecStart=/bin/sh -c 'tar -czf /tmp/backup.tar.gz -C /var/backups/<app> . && %h/.local/bin/drive-backup put /tmp/backup.tar.gz "$(date -u +%%Y%%m%%dT%%H%%M%%SZ).tar.gz"; rm -f /tmp/backup.tar.gz'
   ```
   ```ini
   # ~/.config/systemd/user/backup.timer
   [Timer]
   OnCalendar=*-*-* 04:00
   Persistent=true
   [Install]
   WantedBy=timers.target
   ```
   Then `systemctl --user enable --now backup.timer` (and `loginctl
   enable-linger <user>` so it runs without a login).

## Commands

| Command | What it does |
|---|---|
| `drive-backup put FILE [NAME]` | Upload FILE into the folder (as NAME, which may include subfolders) |
| `drive-backup get NAME FILE` | Download and decrypt NAME into FILE |
| `drive-backup ls [PATH] [--dirs]` | List files in the folder (or PATH inside it) |
| `drive-backup cp NAME NEWNAME` | Copy on Drive's side, nothing downloaded (e.g. to `latest.tar.gz`) |
| `drive-backup rm NAME` | Delete one file |
| `drive-backup move-from OLD/FOLDER` | After changing `DRIVE_BACKUP_FOLDER`: move everything from the old folder, on Drive's side, without decrypting. Rerun to finish an interrupted move |
| `drive-backup check [--max-age DAYS]` | Lists which secrets are set (names only), tests the sign-in while creating the folder if missing, then writes and reads back a small encrypted file (`.backup-check`). Prints rclone's own error on failure. `--max-age 7` skips it if it passed in the last 7 days |
| `drive-backup setup` | One-time setup (above) |
| `drive-backup signin` | Sign in to Drive again, e.g. after `invalid_grant` (the sign-in expired or was revoked), and replace the token in Bitwarden |
| `drive-backup client` | Switch to your own Google OAuth app (below) |
| `drive-backup adopt --from PROJECT [--password-key K] [--salt-key K]` | Copy an existing sign-in and keys from another Bitwarden project into `drive-backup`, never overwriting |
| `drive-backup rclone ARG...` | Run rclone with the remotes set up, e.g. `drive-backup rclone about gdrive:` |

**Nothing waits forever:** each upload or download stops after 5 minutes
(`DRIVE_BACKUP_TIMEOUT`, in seconds), stalled connections give up after 60
seconds, retries are kept short, and long transfers print progress every 15
seconds.

**On Drive** each file shows as `<name>.bin` with its name readable, so you
can tell backups apart there. Contents are encrypted.

## Your own Google app (faster, and needs this repo's privacy policy)

Each rclone call takes a few seconds, mostly because every call refreshes the
sign-in and Google throttles rclone's shared, built-in app. Your own app is
free and much faster:

1. In the [Google Cloud console](https://console.cloud.google.com/):
   1. **Create a project:** project picker → *New project* → any name (e.g.
      `homelab-backup`) → *Create*, then select it.
   2. **Enable the Drive API:** *APIs & Services → Library* → **Google Drive
      API** → *Enable*.
   3. **OAuth consent screen:** *APIs & Services → OAuth consent screen*
      (opens *Google Auth Platform*) → *Get started*:
      * *App information:* any app name and your email as the support email.
      * *Audience:* **External**. *Contact information:* your email.
      * *Branding:* if it asks for a privacy policy link, use
        `https://github.com/philng/drive-backup/blob/main/PRIVACY.md`.
      * *Audience* page: add your Google address under *Test users*, then
        *Publish app* → *Confirm*, so the sign-in doesn't expire after 7 days.
      No scopes or verification needed. When you sign in, Google may warn
      "Google hasn't verified this app": choose *Advanced* → *Go to … (unsafe)*,
      since it's your own app.
   4. **Create the client:** *Clients* → *Create client* → **Desktop app** →
      *Create*. Copy the client ID and secret.
2. Run `drive-backup client`. It asks for both (the secret isn't shown), signs
   in again with your app, and saves the ID, secret and new token in
   Bitwarden. Nothing is saved if you cancel the sign-in.
3. Run `drive-backup check`.

**Older backups become invisible after switching apps.** `drive.file` only
covers files made by the *same* app, so backups uploaded with rclone's
built-in app stay in Drive, but drive-backup can no longer list or restore
them, and the first backup with your app creates a fresh folder next to the
old one. Restore anything you need before switching.

## Recovery

If the Secrets Manager project is lost: create a new `drive-backup` project,
recreate `DRIVE_BACKUP_PASSWORD` and `DRIVE_BACKUP_SALT` with the values from
the "drive-backup recovery keys" note in your personal vault (`bws-kit put`),
then run `drive-backup signin` (and `drive-backup client` first if you used
your own app). Lose the keys and the note, and the backups are unreadable.

## Development

```sh
mise install && mise run check
```

Releases: bump `VERSION` in `drive-backup`, then push a `vX.Y.Z` tag. The
release workflow checks, builds `drive-backup-X.Y.Z.tar.gz` and publishes it
with its SHA-256.
