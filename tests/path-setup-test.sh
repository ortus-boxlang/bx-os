#!/usr/bin/env bash
# `bxrig setup path` end to end in a scratch home: the plan, the managed init, one marked block per rc file, the bash login file,
# zsh and fish, a second run that changes nothing, and a real login shell that then finds the tools. Usage: path-setup-test.sh [binary]
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"
stub_id
chmod +x "$tmp/bin/"*
run() { env BXRIG_STATE_HOME="$tmp/state" BXRIG_CONFIG_HOME="$tmp/cfg" HOME="$tmp/home" PATH="$tmp/bin:$PATH" "$@"; }
h="$tmp/home"
# the folders BxRig and its toolchains install into, each with a tool in it
for d in .local/bin:bxrig .mvm/bin:mvm .bvm/bin:bvm .bvm/current/bin:boxlang-current .cargo/bin:cargo .boxlang/bin:boxlang; do
	mkdir -p "$h/${d%%:*}"; printf '#!/bin/sh\n' > "$h/${d%%:*}/${d##*:}"; chmod +x "$h/${d%%:*}/${d##*:}"
done
fresh_shell() { env -i HOME="$h" PATH=/usr/bin:/bin bash -lic "$1" 2>/dev/null; }

# plan only: nothing is written, exit 2; --dry-run exits 0; root is refused
[[ "$(code "$binary" setup path)" == 2 ]] || fail 'no --yes exits 2'
[[ ! -e "$tmp/cfg" && ! -e "$h/.bashrc" && ! -e "$h/.bash_profile" ]] || fail 'the plan wrote files'
run "$binary" setup path --dry-run --json | jq -e '.ok and (.data.steps | map(.id) == ["path"])' >/dev/null || fail 'the dry run lists one path step'
[[ "$(MOCK_UID=0 code "$binary" setup path --yes)" == 4 ]] || fail 'root is refused with exit 4'

# a fresh home: the managed init, .bashrc and a bash login file are created, one block each
out="$(run "$binary" setup path --yes --json)" || fail "setup path --yes failed: $out"
echo "$out" | jq -e '.ok and (.data.done | map(.id) == ["path"])' >/dev/null || fail "the path step is done: $out"
[[ -r "$tmp/cfg/bxrig/path.sh" ]] && grep -q '\.mvm' "$tmp/cfg/bxrig/path.sh" && grep -q 'current/bin' "$tmp/cfg/bxrig/path.sh" || fail 'the managed init lists the toolchain folders'
[[ "$(grep -c '>>> bxrig path' "$h/.bashrc")" == 1 ]] || fail 'exactly one path block in .bashrc'
grep -q "path.sh" "$h/.bashrc" || fail 'the block sources the managed init'
[[ "$(grep -c '>>> bxrig bashrc' "$h/.bash_profile")" == 1 ]] && grep -q '\.bashrc' "$h/.bash_profile" || fail 'a bash login file that loads .bashrc was created'
# a login shell (what a new terminal or an ssh session is) now finds every tool, not only some
got="$(fresh_shell 'command -v bxrig mvm bvm boxlang boxlang-current cargo' | xargs -n1 basename | tr '\n' ' ')"
[[ "$got" == "bxrig mvm bvm boxlang boxlang-current cargo " ]] || fail "a login shell finds the tools, got: $got"

# a second run changes nothing and nothing is duplicated
before="$(cat "$h/.bashrc" "$h/.bash_profile")"
run "$binary" setup path --yes --json | jq -e '.ok' >/dev/null || fail 'the second run failed'
[[ "$before" == "$(cat "$h/.bashrc" "$h/.bash_profile")" ]] || fail 'the second run changed the rc files'
[[ "$(grep -c '>>> bxrig' "$h/.bashrc")" == 1 && "$(grep -c '>>> bxrig' "$h/.bash_profile")" == 1 ]] || fail 'a block was added twice'

# your own files keep their content: a .bashrc of your own, a .bash_profile that does not load it
rm -rf "$tmp/cfg" "$h/.bashrc" "$h/.bash_profile"
printf '# my bashrc\nalias ll="ls -l"\n' > "$h/.bashrc"
printf '# my profile\nexport EDITOR=nvim\n' > "$h/.bash_profile"
run "$binary" setup path --yes >/dev/null || fail 'setup path with your own files failed'
grep -q '^alias ll=' "$h/.bashrc" && grep -q '^# my bashrc' "$h/.bashrc" || fail 'your .bashrc content was lost'
grep -q '^export EDITOR=nvim' "$h/.bash_profile" && grep -q '>>> bxrig bashrc' "$h/.bash_profile" || fail 'your .bash_profile keeps its content and gets the login block'
[[ "$(fresh_shell 'command -v mvm')" == "$h/.mvm/bin/mvm" ]] || fail 'a login shell finds mvm with your own files in place'
ls "$tmp/cfg/bxrig/"*.bak* "$tmp/state"/* >/dev/null 2>&1 || true

# no .bash_profile, but a .profile that already loads .bashrc (the Debian default): no login block, and no .bash_profile is created
rm -rf "$tmp/cfg" "$h/.bashrc" "$h/.bash_profile"
printf '# ~/.profile\nif [ -n "$BASH_VERSION" ]; then . "$HOME/.bashrc"; fi\n' > "$h/.profile"
run "$binary" setup path --yes >/dev/null || fail 'setup path with a .profile failed'
[[ ! -e "$h/.bash_profile" ]] || fail 'a .bash_profile was created next to a .profile that loads .bashrc'
! grep -q 'bxrig bashrc' "$h/.profile" || fail 'a login block was added to a .profile that already loads .bashrc'
[[ "$(fresh_shell 'command -v bxrig')" == "$h/.local/bin/bxrig" ]] || fail 'a login shell finds bxrig through .profile'
rm -f "$h/.profile"

# zsh gets the block in an existing .zshrc, fish gets a conf.d file, a changed managed init is kept
rm -rf "$tmp/cfg" "$h/.bashrc" "$h/.bash_profile"
printf '# my zshrc\n' > "$h/.zshrc"; mkdir -p "$tmp/cfg/fish"
run "$binary" setup path --yes >/dev/null || fail 'setup path with zsh and fish failed'
grep -q '^# my zshrc' "$h/.zshrc" && [[ "$(grep -c '>>> bxrig path' "$h/.zshrc")" == 1 ]] || fail 'zsh: your .zshrc keeps its content and gets one block'
grep -q 'fish_add_path -g' "$tmp/cfg/fish/conf.d/bxrig-path.fish" || fail 'fish: the conf.d file adds the folders'
echo '# mine' >> "$tmp/cfg/bxrig/path.sh"
run "$binary" setup path --yes >/dev/null || fail 'the run after an edit failed'
grep -q '^# mine' "$tmp/cfg/bxrig/path.sh" || fail 'an edited managed init was overwritten'
echo 'path setup tests passed'
