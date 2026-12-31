"""Tests for scripts/release.py. Run: python3 -m unittest discover -s scripts -p test_release.py"""
from datetime import datetime, timezone
from pathlib import Path
import tempfile
import unittest

from release import bump, finalize_changelog, metadata, prepare_changelog, read_version

BOX = '{\n\t"name": "bxos",\n\t"version": "1.0.0",\n\t"toolchain": {\n\t\t"java": {\n\t\t\t"version": "21"\n\t\t}\n\t}\n}\n'


class ReleaseTest(unittest.TestCase):
	def test_snapshot_and_release_metadata(self):
		with tempfile.TemporaryDirectory() as temporary:
			root = Path(temporary)
			(root / "box.json").write_text(BOX)
			now = datetime(2026, 12, 21, 4, 17, tzinfo=timezone.utc)
			snapshot = metadata(root, True, "412", "a" * 40, now)
			self.assertEqual(snapshot["version"], "1.0.0-snapshot")
			self.assertEqual(snapshot["build_version"], "1.0.0-snapshot+412")
			self.assertEqual(snapshot["channel"], "snapshot")
			self.assertEqual(snapshot["tag"], "snapshot")
			self.assertEqual(snapshot["build_date"], "2026-12-21T04:17:00Z")
			self.assertEqual(snapshot["commit"], "aaaaaaa")
			stable = metadata(root, False, "413", "b" * 40, now)
			self.assertEqual(stable["version"], "1.0.0")
			self.assertEqual(stable["build_version"], "1.0.0+413")
			self.assertEqual(stable["channel"], "stable")
			self.assertEqual(stable["tag"], "v1.0.0")
			self.assertEqual(stable["next_version"], "1.1.0")
			with self.assertRaises(ValueError):
				metadata(root, True, "12a", "a" * 40)
			with self.assertRaises(ValueError):
				metadata(root, True, "1", "abc")

	def test_box_json_must_hold_a_base_version(self):
		with tempfile.TemporaryDirectory() as temporary:
			root = Path(temporary)
			(root / "box.json").write_text(BOX.replace('"1.0.0"', '"1.0.0-dev"'))
			with self.assertRaises(ValueError):
				read_version(root)

	def test_bump_moves_only_the_package_version_to_the_next_minor(self):
		with tempfile.TemporaryDirectory() as temporary:
			root = Path(temporary)
			(root / "box.json").write_text(BOX)
			with self.assertRaises(ValueError):
				bump(root, "0.9.0", regenerate=False)
			self.assertEqual(bump(root, "1.0.0", regenerate=False), "1.1.0")
			text = (root / "box.json").read_text()
			self.assertIn('"version": "1.1.0"', text)
			self.assertIn('"version": "21"', text)
			self.assertEqual(metadata(root, True, "500", "c" * 40)["version"], "1.1.0-snapshot")

	def test_changelog_finalize_and_prepare(self):
		original = "# Changelog\n\n## [Unreleased]\n\n### Added\n- Release automation.\n\n## [0.11.0] - 2026-11-01\n\n- Earlier.\n"
		released, notes = finalize_changelog(original, "1.0.0", "2026-12-21")
		self.assertEqual(notes, "### Added\n- Release automation.")
		self.assertIn("## [Unreleased]\n\n## [1.0.0] - 2026-12-21", released)
		with self.assertRaises(ValueError):
			finalize_changelog(released, "1.0.0", "2026-12-21")
		development = original.replace("- Release automation.\n", "- Release automation.\n- Merged during the release.\n")
		prepared = prepare_changelog(development, original, released, "1.0.0")
		self.assertIn("## [Unreleased]\n\n### Added\n- Merged during the release.\n\n## [1.0.0] - 2026-12-21", prepared)
		self.assertNotIn("- Release automation.\n\n## [1.0.0]", prepared.split("## [1.0.0]")[0])


if __name__ == "__main__":
	unittest.main()
