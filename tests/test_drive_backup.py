"""Offline tests for drive-backup: a fake rclone stands in for Drive, and the
keys come from the environment, so neither Bitwarden nor Google is reached."""
import base64
import importlib.machinery
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLI = os.path.join(ROOT, "drive-backup")
loader = importlib.machinery.SourceFileLoader("drive_backup", CLI)
spec = importlib.util.spec_from_loader("drive_backup", loader)
db = importlib.util.module_from_spec(spec)
loader.exec_module(db)

TOKEN = {"access_token": "ya29.fake", "token_type": "Bearer", "refresh_token": "1//fake",
         "expiry": "2026-01-01T00:00:00Z"}


def wrap(body):
    return f"Paste the following into your remote machine --->\n{body}\n<---End paste\n"


class ParseAuthorize(unittest.TestCase):
    def test_new_base64_format(self):
        blob = base64.urlsafe_b64encode(json.dumps({"token": json.dumps(TOKEN)}).encode()).decode().rstrip("=")
        self.assertEqual(json.loads(db.parse_authorize(wrap(blob))), TOKEN)

    def test_old_json_format(self):
        self.assertEqual(json.loads(db.parse_authorize(wrap(json.dumps(TOKEN)))), TOKEN)

    def test_rejects_missing_or_garbage(self):
        for out in ("", "Waiting for code...", wrap("not-base64!!"), wrap(base64.b64encode(b'{"x":1}').decode())):
            self.assertIsNone(db.parse_authorize(out), out)


class Names(unittest.TestCase):
    def test_client_id_shape(self):
        self.assertTrue(db.looks_like_client_id("123-abc.apps.googleusercontent.com"))
        self.assertFalse(db.looks_like_client_id("GOCSPX-nope"))


class Cli(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.tmp.name
        self.log = os.path.join(t, "log")
        self.drive = os.path.join(t, "drive")
        os.makedirs(self.drive)
        self.env = {"PATH": os.path.join(ROOT, "tests", "fakebin") + os.pathsep + os.environ["PATH"],
                    "HOME": t, "FAKE_RCLONE_LOG": self.log, "FAKE_RCLONE_DIR": self.drive,
                    "DRIVE_BACKUP_FOLDER": "Backups/host", "DRIVE_BACKUP_PASSWORD": "pw",
                    "DRIVE_BACKUP_SALT": "salt", "RCLONE_CONFIG_GDRIVE_TOKEN": "{}"}

    def tearDown(self):
        self.tmp.cleanup()

    def cli(self, *args, ok=True):
        r = subprocess.run([sys.executable, "-I", CLI, *args], env=self.env, capture_output=True, text=True)
        if ok:
            self.assertEqual(r.returncode, 0, r.stderr)
        return r

    def calls(self):
        with open(self.log) as f:
            return [json.loads(ln) for ln in f]

    def test_put_ls_get_roundtrip(self):
        src = os.path.join(self.tmp.name, "a.tar.gz")
        with open(src, "w") as f:
            f.write("data")
        self.cli("put", src, "snap/a.tar.gz")
        self.cli("put", src)
        self.assertEqual(self.cli("ls").stdout, "a.tar.gz\n")
        self.assertEqual(self.cli("ls", "--dirs").stdout, "a.tar.gz\nsnap/\n")
        out = os.path.join(self.tmp.name, "back")
        self.cli("get", "snap/a.tar.gz", out)
        with open(out) as f:
            self.assertEqual(f.read(), "data")

    def test_crypt_remote_matches_existing_backups(self):
        # Same settings the unifi-infra backups were written with, so they stay readable.
        self.cli("ls")
        env = self.calls()[0]["env"]
        self.assertEqual(env, {"RCLONE_CONFIG_BACKUP_TYPE": "crypt",
                               "RCLONE_CONFIG_BACKUP_REMOTE": "gdrive:Backups/host",
                               "RCLONE_CONFIG_BACKUP_FILENAME_ENCRYPTION": "off",
                               "RCLONE_CONFIG_BACKUP_PASSWORD": "obs(pw)",
                               "RCLONE_CONFIG_BACKUP_PASSWORD2": "obs(salt)"})

    def test_check_roundtrip_and_cache(self):
        out = self.cli("check").stdout
        self.assertIn("Drive backup works.", out)
        self.assertIn("worked in the last", self.cli("check", "--max-age", "7").stdout)
        self.assertNotIn(".backup-check", self.cli("ls").stdout)

    def test_rejects_paths_outside_the_folder(self):
        self.assertIn("bad name", self.cli("rm", "../x", ok=False).stderr)

    def test_needs_folder(self):
        del self.env["DRIVE_BACKUP_FOLDER"]
        self.assertIn("DRIVE_BACKUP_FOLDER", self.cli("ls", ok=False).stderr)

    def test_missing_keys_point_to_setup(self):
        del self.env["DRIVE_BACKUP_PASSWORD"]
        self.env["DRIVE_BACKUP_IN_RUN"] = "1"
        self.assertIn("drive-backup setup", self.cli("ls", ok=False).stderr)

    def test_timeout(self):
        from unittest import mock
        with mock.patch.dict(os.environ, self.env), mock.patch.object(db, "ENV", dict(self.env)):
            with mock.patch("sys.stderr"):
                r = db.rclone("sleep", limit=1, capture=True)
        self.assertEqual(r.returncode, 124)

if __name__ == "__main__":
    unittest.main()
