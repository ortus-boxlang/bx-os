#!/usr/bin/env bash
# Plans one Try images run (.github/workflows/try-images.yml, website/docs/try/factory.md) or one live ISO run (.github/workflows/iso.yml) or one Mac image run (.github/workflows/mac.yml): which BxOS CI run to take bxos and the packages
# from, the image version, the channel, and whether a nightly run has nothing new to build.
#
# The image version is the version of the BxOS it ships (the CI run's bxos-version artifact, scripts/release.py): X.Y.Z-snapshot from
# development goes to the snapshot channel and overwrites the last snapshot image; X.Y.Z from a release on main goes to the stable channel.
#
#   plan.sh            env: EVENT (github.event_name), SCHEDULE (github.event.schedule), WR_ID and WR_CONCLUSION (workflow_run),
#                      IN_RUN (a CI run id typed by hand), IN_SNAP, BASE (the images URL), GITHUB_REPOSITORY, GH_TOKEN.
#                      Prints run=, snap=, image=, channel=, revision=, bxos=, skip= lines for $GITHUB_OUTPUT.
#   PLAN_LIB=1 . plan.sh   loads the functions only (tests/try-plan-test.sh)
set -euo pipefail
# the nightly schedule that skips a build when nothing moved (the live ISO's workflow sets its own, .github/workflows/iso.yml)
NIGHTLY_CRON=${NIGHTLY_CRON:-'17 4 * * *'}
# the CPUs the nightly compares in latest.json: the Mac image (.github/workflows/mac.yml) is aarch64 only
PLAN_CPUS=${PLAN_CPUS:-x86_64 aarch64}

# decide EVENT SCHEDULE VERSION_JSON LATEST_JSON: the channel, the image version and skip, from the run's version.json and the
# published latest.json ({} when there is none). Pure. Prints channel=, image=, revision=, bxos=, skip= lines; fails on a bad version.
decide() {
	local event="$1" schedule="$2" ver="$3" latest="$4" version revision bxos channel skip=false
	version="$(jq -r '.version // ""' <<<"$ver")"; revision="$(jq -r '.revision // ""' <<<"$ver")"; bxos="$(jq -r '.build_version // ""' <<<"$ver")"
	[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-snapshot)?$ ]] || { echo "the CI run's version '$version' is not X.Y.Z or X.Y.Z-snapshot" >&2; return 1; }
	[[ "$revision" =~ ^[0-9a-f]{40}$ ]] || { echo "the CI run's revision '$revision' is not a commit id" >&2; return 1; }
	if [[ "$version" == *-snapshot ]]; then channel=snapshot; else channel=stable; fi
	if [[ "$event" == workflow_run && "$channel" != stable ]]; then echo "a release run must carry a release version, not $version" >&2; return 1; fi
	# the nightly run builds only when development moved since the image on the snapshot channel
	if [[ "$event" == schedule && "$schedule" == "$NIGHTLY_CRON" ]]; then
		local cpu built
		skip=true
		for cpu in $PLAN_CPUS; do
			built="$(jq -r --arg c "$channel" --arg a "$cpu" '.[$c][$a].revision // ""' <<<"$latest")"
			[[ "$built" == "$revision" ]] || skip=false
		done
	fi
	printf 'channel=%s\nimage=%s\nrevision=%s\nbxos=%s\nskip=%s\n' "$channel" "$version" "$revision" "$bxos" "$skip"
}

# pick_run: the CI run to take everything from. A release (workflow_run) is that run; a run id typed by hand is that run; otherwise the
# newest finished development run that has both bxos programs, both package folders and its version (a later job may have failed).
pick_run() {
	if [[ "$EVENT" == workflow_run ]]; then
		[[ "${WR_CONCLUSION:-}" == success ]] || { echo "the release CI run $WR_ID did not succeed (${WR_CONCLUSION:-unknown})" >&2; return 1; }
		echo "$WR_ID"; return
	fi
	if [[ -n "${IN_RUN:-}" ]]; then echo "$IN_RUN"; return; fi
	local id names ok n
	for id in $(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs?branch=development&status=completed&per_page=30" --jq '.workflow_runs[].id'); do
		names="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$id/artifacts?per_page=100" --jq '[.artifacts[] | select(.expired | not) | .name] | join(" ")')"
		ok=1; for n in bxos-linux-native bxos-linux-aarch64 bxos-packages-x86_64 bxos-packages-aarch64 bxos-version; do [[ " $names " == *" $n "* ]] || ok=0; done
		if [[ "$ok" == 1 ]]; then echo "$id"; return; fi
	done
	echo "no BxOS CI run on development has the bxos programs, the package folders and bxos-version" >&2; return 1
}

# version_of RUN: that run's version.json (the bxos-version artifact).
version_of() {
	local dir; dir="$(mktemp -d)"
	gh run download "$1" --repo "$GITHUB_REPOSITORY" --name bxos-version --dir "$dir" >/dev/null || { echo "CI run $1 has no bxos-version artifact (runs from before the release flow lack it)" >&2; return 1; }
	cat "$dir/version.json"; rm -rf "$dir"
}

if [[ "${PLAN_LIB:-0}" != 1 ]]; then
	run="$(pick_run)"
	ver="$(version_of "$run")"
	latest="$(curl -fsSL "$BASE/latest.json" 2>/dev/null || echo '{}')"
	snap="${IN_SNAP:-$(date -u +%Y/%m)/01}"
	echo "run=$run"
	echo "snap=$snap"
	decide "$EVENT" "${SCHEDULE:-}" "$ver" "$latest"
fi
