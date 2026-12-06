#!/usr/bin/env bash
# `bxrig input language|locale` with a fake i18n catalog, locale.conf, sudo, sed. Usage: locale-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/i18n/locales" "$tmp/etc"; export LOG="$tmp/log"; : > "$LOG"
printf 'en_US.UTF-8 UTF-8\nes_ES.UTF-8 UTF-8\nes_ES ISO-8859-1\nca_ES@valencia UTF-8\n' > "$tmp/i18n/SUPPORTED"
printf 'language   "European Spanish"\nterritory  "Spain"\n' > "$tmp/i18n/locales/es_ES"
printf 'language   "English"\nterritory  "United States"\n' > "$tmp/i18n/locales/en_US"
printf 'LANG=en_US.UTF-8\n' > "$tmp/etc/locale.conf"
stub_sudo_log
printf '#!/usr/bin/env bash\necho "locale-gen" >> "$LOG"\n' > "$tmp/bin/locale-gen"
printf '#!/usr/bin/env bash\necho "localectl $*" >> "$LOG"\n' > "$tmp/bin/localectl"
printf '#es_ES.UTF-8 UTF-8\n' > "$tmp/etc/locale.gen"
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" USER=dev BXRIG_STATE_HOME="$tmp/state" BXRIG_CONFIG_HOME="$tmp/cfg" BXRIG_I18N="$tmp/i18n" BXRIG_ETC="$tmp/etc" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }

run "$binary" input language status --json | jq -e '.data.language == "en_US" and .data.follows_language' >/dev/null || fail 'status'
run "$binary" input language list | grep -q 'es_ES  *European Spanish (Spain)' || fail 'list names a locale'
run "$binary" input language list | grep -q 'ISO' && fail 'a non UTF-8 entry was listed'
run "$binary" input locale list valencia --json | jq -e '(.data.locales | length) == 1 and .data.locales[0].id == "ca_ES@valencia"' >/dev/null || fail 'list filter and modifier'

[[ "$(code "$binary" input language es_ES)" == 2 ]] || fail 'a change without --yes is a plan'
[[ "$(code "$binary" input language xx_XX --yes)" == 4 ]] || fail 'unknown locale exits 4'
[[ "$(code "$binary" input language nonsense --yes)" == 2 ]] || fail 'not an ID exits 2'
[[ "$(code "$binary" input language auto --yes)" == 2 ]] || fail 'auto is for formats only'
[[ "$(cat "$tmp/etc/locale.conf")" == LANG=en_US.UTF-8 ]] || fail 'the plan changed locale.conf'

run "$binary" input language es-es --dry-run --json | jq -e '.dry_run and (.data.commands | length) == 3 and (.data.commands[2] == "sudo localectl set-locale LANG=es_ES.UTF-8")' >/dev/null || fail 'language dry run'
: > "$LOG"; run "$binary" input language es_ES --yes >/dev/null
grep -q '^es_ES.UTF-8 UTF-8' "$tmp/etc/locale.gen" && has 'sudo locale-gen' && has 'sudo localectl set-locale LANG=es_ES.UTF-8' || fail "language set: $(cat "$LOG")"

run "$binary" input locale en_US --dry-run --json | jq -e '.data.commands[2] | test("LANG=en_US.UTF-8 LC_MEASUREMENT=en_US.UTF-8 LC_MONETARY=en_US.UTF-8 LC_NUMERIC=en_US.UTF-8 LC_PAPER=en_US.UTF-8 LC_TIME=en_US.UTF-8$")' >/dev/null || fail 'formats keep LANG and set five LC vars'
printf 'LANG=es_ES.UTF-8\nLC_TIME=en_GB.UTF-8\nLC_PAPER=en_GB.UTF-8\n' > "$tmp/etc/locale.conf"
run "$binary" input locale status --json | jq -e '.data.formats == "en_GB" and (.data.follows_language | not)' >/dev/null || fail 'formats status'
run "$binary" input locale auto --dry-run --json | jq -e '.data.commands == ["sudo localectl set-locale LANG=es_ES.UTF-8"]' >/dev/null || fail 'auto drops the LC vars'
run "$binary" input language en_US --dry-run --json | jq -e '.data.commands[2] | test("LANG=en_US.UTF-8 LC_PAPER=en_GB.UTF-8 LC_TIME=en_GB.UTF-8$")' >/dev/null || fail 'language keeps other LC vars'
echo ok
