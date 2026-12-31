#!/usr/bin/env python3
"""BxOS release versions, build metadata and next-release preparation (website/docs/developer/release-and-docs.md).

The same flow as MatchBox's scripts/release.py: box.json holds the base version (1.0.0); development builds 1.0.0-snapshot+BUILD
for the snapshot channel, a merge to main releases 1.0.0+BUILD on the stable channel with tag v1.0.0, then development moves to the
next minor (1.1.0). A patch release is a manual bump of box.json on development before merging to main.

  release.py metadata [--snapshot] --build-id N --revision SHA [--json FILE]   key=value lines for $GITHUB_OUTPUT
  release.py finalize --released-version 1.0.0     CHANGELOG.md: Unreleased becomes [1.0.0] - DATE; release_notes.md gets its notes
  release.py bump --released-version 1.0.0         box.json and Version.bx move to the next minor; prints it
  release.py prepare-changelog --released-version 1.0.0 --original-changelog F --released-changelog F
                                                   development's CHANGELOG.md gets the released section, newer notes stay Unreleased
"""
import argparse
from datetime import date, datetime, timezone
from difflib import SequenceMatcher
import json
from pathlib import Path
import re
import subprocess

VERSION_LINE = re.compile(r'^(\s*"version":\s*")([^"]*)(")', re.MULTILINE)


def read_version(root):
	"""The base version from box.json's first "version" key (the package's own; toolchain versions come later)."""
	match = VERSION_LINE.search((root / "box.json").read_text())
	if match is None or not re.fullmatch(r"\d+\.\d+\.\d+", match.group(2)):
		raise ValueError("box.json must contain a base major.minor.patch version")
	return match.group(2)


def metadata(root, snapshot, build_id, revision, now=None):
	"""Everything a build needs to stamp and publish itself."""
	base = read_version(root)
	if not re.fullmatch(r"[0-9]+", build_id):
		raise ValueError("Build ID must be numeric")
	if not re.fullmatch(r"[a-f0-9]{40}", revision):
		raise ValueError("Revision must be a full Git commit SHA")
	version = base + ("-snapshot" if snapshot else "")
	major, minor, _ = map(int, base.split("."))
	return {
		"base_version": base,
		"version": version,
		"build_version": f"{version}+{build_id}",
		"build_id": build_id,
		"build_date": (now or datetime.now(timezone.utc)).strftime("%Y-%m-%dT%H:%M:%SZ"),
		"revision": revision,
		"commit": revision[:7],
		"channel": "snapshot" if snapshot else "stable",
		"tag": "snapshot" if snapshot else f"v{base}",
		"next_version": f"{major}.{minor + 1}.0",
	}


def unreleased_section(text):
	section = re.search(r"^## \[Unreleased\][^\n]*\n(.*?)(?=^## |\Z)", text, re.MULTILINE | re.DOTALL)
	if section is None:
		raise ValueError("Changelog must contain an [Unreleased] section")
	return section


def finalize_changelog(text, version, released_on):
	"""Turns the Unreleased notes into the release's section; returns the new text and the notes."""
	if re.search(rf"^## \[v?{re.escape(version)}\]", text, re.MULTILINE):
		raise ValueError(f"Changelog already contains release {version}")
	section = unreleased_section(text)
	notes = section.group(1).strip()
	replacement = f"## [Unreleased]\n\n## [{version}] - {released_on}\n\n{notes}\n\n"
	return text[:section.start()] + replacement + text[section.end():], notes


def prepare_changelog(development, original, released, version):
	"""Moves only the published notes out of Unreleased, keeping notes merged to development while the release ran."""
	current = unreleased_section(development)
	baseline = unreleased_section(original)
	old_lines = baseline.group(1).splitlines()
	new_lines = current.group(1).splitlines()
	headings = []
	heading = ""
	for line in new_lines:
		if line.startswith("### "):
			heading = line
		headings.append(heading)
	pending = {}
	for operation, _, _, start, end in SequenceMatcher(None, old_lines, new_lines, autojunk=False).get_opcodes():
		if operation not in ("insert", "replace"):
			continue
		for index in range(start, end):
			line = new_lines[index]
			if not line.startswith("### "):
				pending.setdefault(headings[index], []).append(line)
	notes = []
	for head, lines in pending.items():
		body = "\n".join(lines).strip()
		if body:
			notes.append((head + "\n" if head else "") + body)
	release = re.search(rf"^## \[{re.escape(version)}\][^\n]*\n.*?(?=^## |\Z)", released, re.MULTILINE | re.DOTALL)
	if release is None or re.search(rf"^## \[{re.escape(version)}\]", development, re.MULTILINE):
		raise ValueError("Expected one new finalized changelog release")
	section = "## [Unreleased]\n\n" + ("\n\n".join(notes) + "\n\n" if notes else "")
	return development[:current.start()] + section + release.group().rstrip() + "\n\n" + development[current.end():]


def bump(root, released_version, regenerate=True):
	"""Moves box.json to the next minor after a release, then regenerates Version.bx; refuses when development moved on already."""
	current = read_version(root)
	if current != released_version:
		raise ValueError(f"development is at {current}, not released version {released_version}; refusing to overwrite its version")
	major, minor, _ = map(int, current.split("."))
	next_version = f"{major}.{minor + 1}.0"
	path = root / "box.json"
	text, count = VERSION_LINE.subn(rf"\g<1>{next_version}\g<3>", path.read_text(), count=1)
	if count != 1:
		raise ValueError("Could not update the version in box.json")
	path.write_text(text)
	if regenerate:
		subprocess.run(["bash", str(root / "bootstrap" / "gen-version.sh")], check=True)
	return next_version


def main():
	parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	parser.add_argument("command", choices=["metadata", "finalize", "bump", "prepare-changelog"])
	parser.add_argument("--root", type=Path, default=Path("."))
	parser.add_argument("--snapshot", action="store_true")
	parser.add_argument("--build-id")
	parser.add_argument("--revision")
	parser.add_argument("--json", type=Path)
	parser.add_argument("--released-version")
	parser.add_argument("--original-changelog", type=Path)
	parser.add_argument("--released-changelog", type=Path)
	args = parser.parse_args()
	if args.command == "prepare-changelog":
		if args.released_version is None or args.original_changelog is None or args.released_changelog is None:
			parser.error("prepare-changelog requires --released-version, --original-changelog and --released-changelog")
		path = args.root / "CHANGELOG.md"
		path.write_text(prepare_changelog(path.read_text(), args.original_changelog.read_text(), args.released_changelog.read_text(), args.released_version))
		return
	if args.command == "bump":
		if args.released_version is None:
			parser.error("bump requires --released-version")
		print(bump(args.root, args.released_version))
		return
	if args.command == "finalize":
		if args.released_version is None:
			parser.error("finalize requires --released-version")
		if args.released_version != read_version(args.root):
			parser.error("Released version must match box.json")
		path = args.root / "CHANGELOG.md"
		changelog, notes = finalize_changelog(path.read_text(), args.released_version, date.today().isoformat())
		path.write_text(changelog)
		(args.root / "release_notes.md").write_text(notes + "\n")
		return
	if args.build_id is None or args.revision is None:
		parser.error("metadata requires --build-id and --revision")
	info = metadata(args.root, args.snapshot, args.build_id, args.revision)
	if args.json is not None:
		args.json.write_text(json.dumps(info, indent=2) + "\n")
	for key, value in info.items():
		print(f"{key}={value}")


if __name__ == "__main__":
	main()
