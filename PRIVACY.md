# Privacy policy

*Applies to the Google OAuth app used by drive-backup. Last updated: 11 December 2026.*

drive-backup is a personal tool. Its owner uses it to back up their own
computers, virtual machines and containers to their own Google Drive. It is not
offered as a service, and nobody else signs in to its OAuth app.

**What it accesses.** The app requests only the `drive.file` scope. With that
scope, Google lets it see and change only the files and folders that the app
itself created, which is the owner's backup folder. It cannot see or read any
other file in the Drive.

**What it does with the data.** It uploads backup files into that folder,
lists them, downloads them for a restore, and deletes old ones. Every file is
encrypted on the owner's own machine before it is uploaded, with keys that
only the owner holds. Google stores only the encrypted files.

**What it shares.** Nothing. No data from Google is sent to any server other
than Google's own, or to any third party. There are no analytics, no ads and
no tracking. Nothing is sold.

**Where tokens are kept.** The Google sign-in token is stored encrypted in the
owner's own Bitwarden Secrets Manager. It is never written to disk in plain
text and never shared.

**Removing access.** The owner can revoke the app's access at any time at
<https://myaccount.google.com/permissions>. That stops all access at once. The
backup files remain in Drive until the owner deletes them.

**Contact.** Questions about this policy: open an issue at
<https://github.com/philng/drive-backup/issues>.

drive-backup's use and transfer of information received from Google APIs
adheres to the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy),
including the Limited Use requirements.
