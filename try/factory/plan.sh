#!/usr/bin/env bash
# Plans one Try images run (.github/workflows/try-images.yml, website/docs/try/factory.md) or one live ISO run (.github/workflows/iso.yml) or one Mac image run (.github/workflows/mac.yml): which BxOS CI run to take bxos and the packages
# from, the image version, the channel, and whether a nightly run has nothing new to build.
#
# The image version is the version of the BxOS it ships (the CI run's bxos-version artifact, scripts/release.py): X.Y.Z-snapshot from
# development goes to the snapshot channel and overwrites the last snapshot image; X.Y.Z from a release on main goes to the stable channel.
# A stable build has a build id, the build date as YYYYMMDD (decided 2027-01-02): a release on main makes a new X.Y.Z, and the monthly
# rebuild (MONTHLY_CRON, the first such day of each month) builds the newest main release again with a new build id, on the newest
# stable week of the package mirror. The monthly rebuild skips when a stable build went out in the last 7 days.
#
#   plan.sh            env: EVENT (github.event_name), SCHEDULE (github.event.schedule), WR_ID and WR_CONCLUSION (workflow_run),
#                      IN_RUN (a CI run id typed by hand), IN_SNAP (a mirror week typed by hand), BASE (the images URL), MIRROR (the package mirror), GITHUB_REPOSITORY, GH_TOKEN.
#                      MONTHLY_CRON (the monthly rebuild's schedule), TODAY (YYYYMMDD, default today in UTC).
#                      Prints run=, snap=, image=, channel=, revision=, bxos=, build_id=, monthly=, skip= lines for $GITHUB_OUTPUT.
#   PLAN_LIB=1 . plan.sh   loads the functions only (tests/try-plan-test.sh)
set -euo pipefail
# the nightly schedule that skips a build when nothing moved (the live ISO's workflow sets its own, .github/workflows/iso.yml)
NIGHTLY_CRON=${NIGHTLY_CRON:-'17 4 * * *'}
# the monthly stable rebuild: a weekly schedule (the day after the package mirror's Monday run) that builds only in the first 7 days of
# the month; each workflow sets its own
MONTHLY_CRON=${MONTHLY_CRON:-'23 7 * * 2'}
# the build date, YYYYMMDD: the build id of a stable build
TODAY=${TODAY:-$(date -u +%Y%m%d)}
# the CPUs the nightly compares in latest.json: the Mac image (.github/workflows/mac.yml) is aarch64 only
PLAN_CPUS=${PLAN_CPUS:-x86_64 aarch64}
# the package mirror (.github/workflows/mirror.yml): each CPU folder has latest.json (the newest week) and stable.json (the newest
# week a nightly ISO passed on)
MIRROR=${MIRROR:-https://downloads.ortussolutions.com/ortussolutions/bxos/mirror}

# monthly EVENT SCHEDULE: whether this run is the monthly stable rebuild
monthly() { [[ "$1" == schedule && "$2" == "$MONTHLY_CRON" ]]; }

# days_between FROM TO: whole days from FROM to TO, both YYYYMMDD
days_between() { echo $(( ( $(date -u -d "$2" +%s) - $(date -u -d "$1" +%s) ) / 86400 )); }

# recent_stable LATEST_JSON: the newest stable build id in the published latest.json across PLAN_CPUS, or nothing
recent_stable() {
	local cpu id newest=""
	for cpu in $PLAN_CPUS; do
		id="$(jq -r --arg a "$cpu" '.stable[$a].buildId // ""' <<<"$1")"
		[[ "$id" =~ ^[0-9]{8}$ ]] || continue
		[[ -z "$newest" || "$id" > "$newest" ]] && newest="$id"
	done
	echo "$newest"
}

# decide EVENT SCHEDULE VERSION_JSON LATEST_JSON: the channel, the image version, the build id and skip, from the run's version.json and
# the published latest.json ({} when there is none). Pure but for TODAY. Prints channel=, image=, revision=, bxos=, build_id=, monthly=,
# skip= lines; fails on a bad version.
decide() {
	local event="$1" schedule="$2" ver="$3" latest="$4" version revision bxos channel skip=false build_id="" is_monthly=false last
	version="$(jq -r '.version // ""' <<<"$ver")"; revision="$(jq -r '.revision // ""' <<<"$ver")"; bxos="$(jq -r '.build_version // ""' <<<"$ver")"
	[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-snapshot)?$ ]] || { echo "the CI run's version '$version' is not X.Y.Z or X.Y.Z-snapshot" >&2; return 1; }
	[[ "$revision" =~ ^[0-9a-f]{40}$ ]] || { echo "the CI run's revision '$revision' is not a commit id" >&2; return 1; }
	if [[ "$version" == *-snapshot ]]; then channel=snapshot; else channel=stable; fi
	if [[ "$event" == workflow_run && "$channel" != stable ]]; then echo "a release run must carry a release version, not $version" >&2; return 1; fi
	[[ "$channel" == stable ]] && build_id="$TODAY"
	if monthly "$event" "$schedule"; then
		is_monthly=true
		[[ "$channel" == stable ]] || { echo "the monthly rebuild must take a release run, not $version" >&2; return 1; }
		# the schedule is weekly; only its first day of the month builds
		(( 10#${TODAY:6:2} <= 7 )) || skip=true
		last="$(recent_stable "$latest")"
		[[ -n "$last" ]] && (( $(days_between "$last" "$TODAY") < 7 )) && skip=true
	fi
	# the nightly run builds only when development moved since the image on the snapshot channel
	if [[ "$event" == schedule && "$schedule" == "$NIGHTLY_CRON" ]]; then
		local cpu built
		skip=true
		for cpu in $PLAN_CPUS; do
			built="$(jq -r --arg c "$channel" --arg a "$cpu" '.[$c][$a].revision // ""' <<<"$latest")"
			[[ "$built" == "$revision" ]] || skip=false
		done
	fi
	printf 'channel=%s\nimage=%s\nrevision=%s\nbxos=%s\nbuild_id=%s\nmonthly=%s\nskip=%s\n' "$channel" "$version" "$revision" "$bxos" \
		"$build_id" "$is_monthly" "$skip"
}

# pick_run: the CI run to take everything from. A release (workflow_run) is that run; a run id typed by hand is that run; the monthly
# rebuild takes the newest finished main run (the newest release) with what the build needs; otherwise the newest finished development
# run that has both bxos programs, both package folders and its version (a later job may have failed).
pick_run() {
	if [[ "$EVENT" == workflow_run ]]; then
		[[ "${WR_CONCLUSION:-}" == success ]] || { echo "the release CI run $WR_ID did not succeed (${WR_CONCLUSION:-unknown})" >&2; return 1; }
		echo "$WR_ID"; return
	fi
	if [[ -n "${IN_RUN:-}" ]]; then echo "$IN_RUN"; return; fi
	local id names ok n branch=development
	monthly "$EVENT" "${SCHEDULE:-}" && branch=main
	for id in $(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs?branch=$branch&status=completed&per_page=30" --jq '.workflow_runs[].id'); do
		names="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$id/artifacts?per_page=100" --jq '[.artifacts[] | select(.expired | not) | .name] | join(" ")')"
		ok=1; for n in bxos-linux-native bxos-linux-aarch64 bxos-packages-x86_64 bxos-packages-aarch64 bxos-version; do [[ " $names " == *" $n "* ]] || ok=0; done
		if [[ "$ok" == 1 ]]; then echo "$id"; return; fi
	done
	echo "no BxOS CI run on $branch has the bxos programs, the package folders and bxos-version" >&2; return 1
}

# version_of RUN: that run's version.json (the bxos-version artifact).
version_of() {
	local dir; dir="$(mktemp -d)"
	gh run download "$1" --repo "$GITHUB_REPOSITORY" --name bxos-version --dir "$dir" >/dev/null || { echo "CI run $1 has no bxos-version artifact (runs from before the release flow lack it)" >&2; return 1; }
	cat "$dir/version.json"; rm -rf "$dir"
}

# mirror_week FILE: the oldest week in the package mirror's FILE (latest.json or stable.json) across PLAN_CPUS, so every CPU has
# it; nothing when a CPU has none yet
mirror_week() {
	local cpu folder date oldest=""
	for cpu in $PLAN_CPUS; do
		folder=arch; [[ "$cpu" == aarch64 ]] && folder=archlinuxarm
		date="$(curl -fsSL "$MIRROR/$folder/$1" 2>/dev/null | jq -r '.date // ""' 2>/dev/null || true)"
		[[ "$date" =~ ^[0-9]{4}/[0-9]{2}/[0-9]{2}$ ]] || return 0
		[[ -z "$oldest" || "$date" < "$oldest" ]] && oldest="$date"
	done
	echo "$oldest"
}

# pick_snap CHANNEL: the mirror week the build reads: IN_SNAP when typed by hand; the stable week for the stable channel; else the
# newest week; the first of the month when the mirror has neither yet (the build then reads the upstream safety net)
pick_snap() {
	local snap="${IN_SNAP:-}"
	[[ -z "$snap" && "$1" == stable ]] && snap="$(mirror_week stable.json)"
	[[ -n "$snap" ]] || snap="$(mirror_week latest.json)"
	[[ -n "$snap" ]] || snap="$(date -u +%Y/%m)/01"
	echo "$snap"
}

if [[ "${PLAN_LIB:-0}" != 1 ]]; then
	run="$(pick_run)"
	ver="$(version_of "$run")"
	latest="$(curl -fsSL "$BASE/latest.json" 2>/dev/null || echo '{}')"
	plan="$(decide "$EVENT" "${SCHEDULE:-}" "$ver" "$latest")"
	echo "run=$run"
	echo "snap=$(pick_snap "$(sed -n 's/^channel=//p' <<<"$plan")")"
	echo "$plan"
fi
