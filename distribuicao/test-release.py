"""Exercise release guards with synthetic remote states."""
import unittest
from unittest.mock import patch

from release import TAG, TITLE, VERSION, release_state, verify_assets

SHA = "a" * 40
TAG_REF = {"name": TAG, "commit": {"sha": SHA}}
RELEASE = {"id": 1, "tag_name": TAG, "name": TITLE, "prerelease": True, "draft": False}


class ReleaseTests(unittest.TestCase):
    def test_empty_version(self):
        self.assertIsNone(release_state([], [], SHA))

    def test_same_version(self):
        self.assertEqual(release_state([TAG_REF], [RELEASE], SHA), RELEASE)

    def test_conflicts(self):
        for tags, releases, sha in (
            ([TAG_REF], [], SHA),
            ([], [RELEASE], SHA),
            ([TAG_REF, dict(TAG_REF, name=VERSION)], [RELEASE], SHA),
            ([dict(TAG_REF, name=VERSION)], [dict(RELEASE, tag_name=VERSION)], SHA),
            ([TAG_REF], [dict(RELEASE, draft=True)], SHA),
            ([TAG_REF], [dict(RELEASE, prerelease=False)], SHA),
            ([TAG_REF], [RELEASE], "b" * 40),
            ([TAG_REF], [RELEASE, dict(RELEASE, tag_name="old")], SHA),
        ):
            with self.subTest(tags=tags, releases=releases, sha=sha):
                with self.assertRaises(ValueError):
                    release_state(tags, releases, sha)

    def test_asset_integrity(self):
        import hashlib

        assets = [{"id": 2, "name": "example.zip"}]
        expected = {"example.zip": hashlib.sha256(b"valid asset").hexdigest()}
        with patch("release.items", return_value=assets), patch("release.api", return_value=b"valid asset"):
            verify_assets(RELEASE, expected)
        with patch("release.items", return_value=[]):
            with self.assertRaises(ValueError):
                verify_assets(RELEASE, expected)
        with patch("release.items", return_value=assets), patch("release.api", return_value=b"wrong asset"):
            with self.assertRaises(ValueError):
                verify_assets(RELEASE, expected)


if __name__ == "__main__":
    unittest.main()
