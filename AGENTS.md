# Rules for anyone who writes code in this repository

## Every BoxLang function has DocBox docs

Every function in every BoxLang class (`.bx`) and script has a DocBox comment, **public or private**. So does every class. This holds for all new code and for every function you change.

```boxlang
/**
 * Splits a skipped step's reason into the text for people and the command to do it later.
 *
 * @param reason The reason a step was skipped, for example "could not run (exit 4): error: ...; do it later: bxrig ...".
 *
 * @return A struct { why, fix }: the cleaned reason and the command ("" when there is none).
 */
function split( reason ) {
	...
}
```

- Start with a one-sentence summary of what the function does (not how). Add detail below it when the behaviour is not obvious: units, what an empty value means, side effects, exit codes.
- `@param NAME` for every argument (what it is, its unit or allowed values, its default when it has one) and `@return` for what comes back. Say when it returns an exit code, a struct and which keys, or nothing.
- Put a `/** ... */` block on the class too: what it is for and the commands or classes it works with.
- Keep the `//` comments for the *why* inside a function. The DocBox block says what the function is; it is not a place for notes to yourself.
- Tests (`*.bxs`) and generated classes are exempt; helper closures need no block.

The existing code is being brought up to this rule in one pass of its own (a docs PR). Until then, do not leave a function you add or change without its block.

## Repository custom skills

Read the relevant skill before working in these areas:

- `.agents/custom-skills/bxrig-development-workflow/SKILL.md` for build, install, generated-file, test, and safety workflow.
- `.agents/custom-skills/bxrig-noctalia-development/SKILL.md` for Noctalia plugin manifests, panels, widgets, installation, and IPC.
- `.agents/custom-skills/bxrig-ui-debugging/SKILL.md` for effective settings layers, stale panels, caches, and runtime diagnostics.
- `.agents/custom-skills/bxrig-keyboard-menu/SKILL.md` for keyboard layouts, XKB catalog discovery, the Setup > Keyboard menu, Mac-style shortcuts, xremap, and shortcut debugging.
- `.agents/custom-skills/bxrig-connect-plugin/SKILL.md` for the connect plugin (panels, store, admin prompt, bar widgets).
- `.agents/custom-skills/bxrig-appearance-settings/SKILL.md` for bar, dock, island and theme settings and Noctalia config keys.
- `.agents/custom-skills/bxrig-boxlang-gotchas/SKILL.md` for BoxLang pitfalls and the command, docs and test conventions.
- `.agents/custom-skills/bxrig-rig-testing/SKILL.md` for checking panels in a real Noctalia session.
- `.agents/custom-skills/bxrig-power-panel/SKILL.md` for power, battery and charging.

### BxRig-specific reminders

- Keep **Installer Wizard** (`bxrig init`) distinct from **Welcome setup** (`bxrig welcome`). The installer belongs under the Setup menu but is not the focused desktop-settings picker.
- A menu action that should remain in Noctalia must open a valid enabled panel; do not implement it as a terminal command merely because the CLI already has a picker.
- For keyboard layouts, use the system XKB catalog and preserve layout variants. Do not add one hard-coded language at a time.
- Before changing a shortcut, compare `bxrig keys show`, the generated `~/.config/hypr/bxrig.lua`, `hyprctl binds -j`, and `~/.config/xremap/config.yml`. Do not assume a displayed key is the key Hyprland receives.
- Do not overwrite drifted Noctalia or user config files without checking `bxrig config diff` and preserving intentional user changes.
