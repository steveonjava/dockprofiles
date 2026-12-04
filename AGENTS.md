# AGENTS.md

`dockprofiles` is a macOS-only, single-file POSIX `sh` tool that gives each
Firefox profile its own Dock icon by building one launcher clone of Firefox.app
per profile. See `README.md` for users and `docs/how-it-works.md` for the design.

## Driving it as an agent

- Run it without installing: `curl -fsSL <raw URL>/dockprofiles | sh -s -- <command> [flags]`, or `sh ./dockprofiles ...` from a checkout.
- **Never rely on prompts.** Always pass `--yes` and the flags for every answer. Without a TTY the tool never prompts; it exits `2` and names what is missing.
- Add `--json` for machine-readable stdout. Messages go to stderr, data to stdout.
- Use `--dry-run` first for anything that changes disk. `doctor --json` checks state without changing it.
- Exit codes: `0` ok, `1` error, `2` usage, `3` warnings (doctor), `4` precondition (profile or launcher is running; quit it, don't force it).
- Typical flow: `init --yes --root DIR`, then `add NAME --yes --profile-source fresh|copy:PROFILE --icon auto --json`, then `launch NAME`.
- `icon NAME FILE` changes an icon in place (exit 4 if the launcher is open: ask the user to quit it, don't kill it).
- `remove NAME --delete-profile --yes` permanently deletes profile data: only with explicit user consent.
- Ask the user before copying an existing profile (it can be large) and before enabling `autosync`.

## Hard rules for changes to this repo

- **Never read, modify or delete anything under `~/Library/Application Support/Firefox` except `add --profile-source copy`, which only reads.** Never write `profiles.ini`/`installs.ini`; the design avoids touching them on purpose.
- Never modify `/Applications/Firefox.app`. Launchers are clones; the source stays pristine.
- Tests must use a throwaway `HOME` and the stub Firefox from `tests/run.sh`. Never run a test against the user's real profiles.
- Keep it POSIX `sh`, dependency-free (only tools every Mac has: PlistBuddy, codesign, sips, iconutil, osascript, plutil, lsof, awk, sed). No Python/Node/jq.
- Keep the `main()` + `main "$@" </dev/null` shape at the bottom: it makes `curl | sh` safe (truncated downloads can't run partially; children can't swallow script text).
- Every interactive prompt must have a flag equivalent, and must degrade to an error (exit 2) or a default when there is no TTY.
- No personal data (names, emails, absolute home paths) in code, docs, tests or commits.

## Verify before committing

```sh
shellcheck -s sh dockprofiles tests/run.sh
sh tests/run.sh
```

For changes to launch behavior, also test for real with a throwaway profile
(`--root ~/DockProfiles-try --apps-dir ~/Applications/DockProfilesTry`, and
`DP_CONFIG_DIR` pointed at a temp dir): `launch`, then check with `lsof -p PID`
and `lsappinfo list` that the process holds only the intended profile folder and
reports the launcher's bundle ID, and that Firefox's `profiles.ini` is unchanged.
Clean up the throwaway launcher and folders afterwards.
