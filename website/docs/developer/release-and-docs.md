---
title: Releases and docs
order: 16
summary: How these docs are written, built, versioned and translated, and how releases and channels work.
---

# Releases and docs

This page covers the docs site and the release flow. For code rules see [Code rules](code-rules.md).

The docs are built with [bxSites](https://bxsites.io) from `website/` and `bxsites.yaml` (the manual is `website/docs/`, served at /docs), and published to GitHub Pages at <https://www.bxos.ai> by `.github/workflows/docs.yml` on a push to `development` that changes the website. A pull request builds and audits the site without publishing it, and a change that only touches docs or the website does not run BxOS CI.

The home and marketing pages are the Markdown files directly in `website/` (`layout: landing`, theme file `website/.theme/landing.bxm`). The Apps page lists the app catalog: `boxlang tools/site_apps.bxs` writes `website/data/apps.json` (not committed), so run it before a local `bxSites build`. Blog posts go in `website/blog/posts/`.

## Preview the docs

```bash
bx-module install bx-sites
boxlang bxSites serve           # build and serve with live reload
boxlang bxSites build           # build to site/
boxlang bxSites audit           # check the built site, links included
```

Run `audit` before you open a pull request: CI runs it too.

## Add or edit a page

1. Put the Markdown file in the section folder where readers will look for it.
2. Start it with frontmatter:

   ```yaml
   ---
   title: Add a command
   order: 83
   summary: One sentence that says what the page helps you do.
   ---
   ```

3. Link to other pages with relative paths (`../build/boxlang.md`), never absolute URLs.
4. Run `boxlang bxSites serve` and look at it.

| Section | Folder | Order |
|---|---|---|
| Home | `website/docs/index.md` | 1 |
| Start | `website/docs/start/` | 10 |
| Desktop | `website/docs/desktop/` | 20 |
| Customize | `website/docs/customize/` | 30 |
| Build | `website/docs/build/` | 40 |
| AI | `website/docs/ai/` | 50 |
| Data | `website/docs/data/` | 60 |
| Maintain | `website/docs/maintain/` | 70 |
| Developer | `website/docs/developer/` | 80 |
| Reference | `website/docs/reference/` | 90 |
| Architecture | `website/docs/architecture/` | 100 |

> **Warning:** `website/docs/reference/commands.md` and `command-flags.md` are generated from `website/docs/reference/cli.json` by `bootstrap/gen-docs.sh`. Edit `cli.json` and regenerate; never edit those two by hand. See [Add a command](add-a-command.md).

### Writing style

- Lead with what the reader will do. Show the shortest working example first.
- Short paragraphs, numbered steps for tasks, tables for choices.
- Put edge cases and long option tables under an `## Advanced` heading at the bottom.
- Use blockquotes for callouts: `> **Tip:**`, `> **Note:**`, `> **Warning:**`.
- `{{ version }}` and `{{ installUrl }}` are site variables from `bxsites.yaml`.

### Diagrams

Use a fenced `mermaid` block. Keep it small (about ten nodes), label nodes in double quotes, avoid special characters, and put a one-line sentence before it saying what it shows.

````markdown
```mermaid
flowchart LR
  A["Edit"] --> B["Build"] --> C["Test"]
```
````

### Screenshots and clips

Images live in `website/assets/screenshots/` (`.webp`) and clips in `website/assets/clips/` (`.webm`, and `.gif` for places that cannot play video). Name them after the feature: `control-center-dashboard.webp`.

```markdown
![The Control Center dashboard](../../assets/screenshots/control-center-dashboard.webp)

<video src="/assets/clips/control-center.webm" poster="/assets/screenshots/control-center-dashboard.webp" autoplay loop muted playsinline width="100%"></video>
```

Always write alt text that says what the picture shows. A clip needs a `poster` screenshot. `tools/record-term.py` records a terminal command for docs and pull requests.

### Links

Every relative link must resolve. `boxlang bxSites audit` finds the broken ones. Fix them before you push.

## Versions

`docs/` is the version being written, **{{ version }}**. When it ships, freeze a copy:

```bash
boxlang bxSites version:new --name=1.0.x      # freezes docs/versions/1.0.x
```

Then set `versions.default: "1.0.x"` in `bxsites.yaml`. The release is served at the root and `docs/` becomes `/next/`. Every theme gets a version switcher.

- Patch releases edit `docs/versions/1.0.x/` in place.
- A new minor or major release cuts a new version.

## Languages

English only for now. To add one:

```bash
boxlang bxSites i18n:new --code=es
```

List it under `i18n.locales` in `bxsites.yaml`. `boxlang bxSites i18n:status` reports coverage.

## Releases

One version for everything: `box.json` holds the base version (`1.0.0`), the same flow as MatchBox and BoxLang.

| What you do | Version | What ships |
|---|---|---|
| Push to `development` | `1.0.0-snapshot+BUILD` | The `snapshot` channel, and a rolling `snapshot` GitHub prerelease. |
| Merge `development` into `main` | `1.0.0+BUILD` | The `stable` channel, tag `v1.0.0`, a GitHub release with the CHANGELOG notes, and the stable Try images. |

BUILD is the CI run number. After a release, CI moves `development` to the next minor (`1.1.0`) and keeps any notes merged meanwhile under Unreleased. For a patch release, set `box.json` to `1.0.1` on `development` by hand, then merge to `main`.

```mermaid
flowchart LR
  D["push to development"] --> S["1.0.0-snapshot+BUILD, snapshot channel"]
  M["merge to main"] --> R["1.0.0, stable, tag v1.0.0"]
  R --> N["development bumped to 1.1.0"]
  R --> T["stable Try images 1.0.0"]
```

Write what changes under `## [Unreleased]` in `CHANGELOG.md` as you go: the release turns it into the release notes.

### Build identity

Every build says exactly which one it is, so a running program or VM can be matched to its download.

| Where | What it shows |
|---|---|
| `bxos version`, `bxos about` | `BxOS 1.0.0-snapshot+412`, then `build 412, commit abc1234, built 2026-12-21 04:17 UTC` (`--json`: `version`, `full`, `build`, `built`, `commit`). A local build says `local build`. |
| `version-latest.properties` on S3 | `version` (the full build), `buildId`, `commit`, `builtAt` |
| A Try image | `/usr/lib/bxos/full-os.json`: the image `build`, `built`, `commit` and the `bxos` build it ships ([Full OS mode](../try/full-os-mode.md)), and the same fields in its download manifest |

`bootstrap/gen-version.sh` writes `src/bxos/util/Version.bx` from `box.json`. The checked-in class is a local build (`1.0.0-snapshot`, no build id); CI stamps the build into the program before it compiles and never commits it.

### Try images

`.github/workflows/try-images.yml` builds the images from a finished CI run ([The image factory](../try/factory.md)):

| When | Image | Channel |
|---|---|---|
| Nightly, 04:17 UTC, when `development` moved since the snapshot image | `1.0.0-snapshot`, replaces the last one | `snapshot` |
| By hand (Actions tab) | the chosen run's version | from that version |
| A release (BxOS CI succeeded on `main`) | `1.0.0`, build `YYYYMMDD` | `stable` |
| Monthly, the first Tuesday, 07:23 UTC | the newest release again, a new build `YYYYMMDD` | `stable` |

### Stable builds and build ids

Every stable build has a build id, the build date as `YYYYMMDD` (`try/factory/plan.sh`, decided 2027-01-02). It goes in the folder and
the file name, so a build is never replaced: `1.2.0/20270201/bxos-1.2.0-20270201-x86_64.iso`, the same for the Try images
(`bxos-try-1.2.0-20270201-x86_64.img.zst`). The Mac image keeps its zip name, because its `installer_data.json` names it, in the same
`1.2.0/20270201/` folder. Each manifest and `latest.json` entry carries `buildId`, and
`latest.json` points the stable channel at the newest build. Snapshot builds have no build id and replace the last one.

- **A merge to `main`:** a new version `X.Y.Z` and that day's build.
- **Monthly:** the ISO, the Try images and the Mac image are rebuilt from the same `main` code, with packages from the package mirror's
  stable week ([Package mirror](../try/mirror.md)), and a new build id. It runs on the first Tuesday of the month (the day after the
  mirror's Monday run) and skips when a stable build went out in the last 7 days.
- **A failed build** publishes nothing; the previous build stays current.

### Live ISO

`.github/workflows/iso.yml` builds the live ISO for both CPUs from a finished CI run, the same way, installs each one under QEMU, and publishes those whose installs pass to `ortussolutions/bxos/iso/VERSION/` (a stable ISO to `VERSION/BUILD_ID/`), with `latest.json` naming the newest of each channel ([Live ISO installer](../try/live-iso-plan.md)):

| When | ISO | Channel |
|---|---|---|
| Nightly, 05:17 UTC, when `development` moved since the snapshot ISO | `1.0.0-snapshot`, replaces the last one | `snapshot` |
| By hand (Actions tab) | the chosen run's version | from that version |
| A release (BxOS CI succeeded on `main`) | `1.0.0`, build `YYYYMMDD` | `stable` |
| Monthly, the first Tuesday, 08:47 UTC | the newest release again, a new build `YYYYMMDD` | `stable` |

The Mac image (`.github/workflows/mac.yml`) follows the same table: nightly at 06:37 UTC, monthly on the first Tuesday at 10:17 UTC.

An ISO whose installs fail is held back and the run turns red; the aarch64 ISO is published marked `untested` until an aarch64 install has passed once.

CI signs and publishes the binary and the one-line installer. Users pick a channel with `bxos update channel`. See [Updates and channels](../maintain/updates.md) and [Security](../maintain/security.md).

## Advanced

- **Who builds what.** `.github/workflows/ci.yml` runs the tests, the S3 publish job (`main` publishes under `releases/VERSION`, a `development` push under `snapshots/`) and job 10, the GitHub release and the bump. `scripts/release.py` computes the versions and edits `CHANGELOG.md` and `box.json`; `scripts/test_release.py` tests it. Pushing to `main` and `development` from job 10 needs branch protection to let `github-actions[bot]` push. `docs.yml` builds the docs and first runs `bootstrap/gen-docs.sh --check`, so a stale command reference fails the docs build.
- **MatchBox builds.** BxOS does not build or publish MatchBox. `scripts/get-matchbox.sh` downloads the official snapshot (MatchBox CI builds it from the `develop` branch on every push) and checks its SHA-256 from `version.json`; with `--from-source`, `--ref` or `--repo` it builds a branch instead. `box.json` `toolchain.matchbox` names the version, branch and channel.
- **Release signing.** The release key is generated with `scripts/gen-signing-key.sh`; the update flow verifies an Ed25519 signature and the SHA-256 of the binary.
