---
name: dockprofiles
description: Give each Firefox profile its own Dock icon on macOS. Use when a user on macOS has several Firefox profiles (work/personal/etc.) and cannot tell their windows apart in the Dock or Cmd-Tab, or asks for per-profile Firefox icons, launchers or Dock pins. macOS only.
---

# dockprofiles

Firefox on macOS shows one icon for every profile. `dockprofiles` builds one
launcher per profile (a clone of Firefox.app with its own name, icon and identity)
so each profile has its own Dock tile. macOS only. Single shell script, no
dependencies.

## Run it

```sh
curl -fsSL https://raw.githubusercontent.com/steveonjava/dockprofiles/main/dockprofiles | sh -s -- <command> [flags]
```

Or `sh ./dockprofiles <command>` from a checkout, or after `... | sh -s -- install`
just `dockprofiles <command>`.

## Rules for agents

1. **Always pass `--yes` and explicit flags.** Without a TTY the tool never prompts; it exits 2 naming what is missing.
2. Add `--json` for parseable stdout (messages go to stderr).
3. Use `--dry-run` before anything that changes disk; use `doctor --json` to inspect.
4. Exit codes: 0 ok, 1 error, 2 usage, 3 warnings, 4 a profile or launcher is running (ask the user to quit it).
5. Ask the user before: copying an existing profile (can be large), `remove --delete-profile` (deletes data), `autosync on`.

## Flow

```sh
dockprofiles doctor --json                         # state of any existing setup
dockprofiles init --yes --root ~/DockProfiles      # first time; default root is ~/DockProfiles
dockprofiles add work --yes --profile-source fresh --icon auto --json
dockprofiles add personal --yes --profile-source copy:default-release --icon auto --json
dockprofiles icon work ~/Pictures/work.icns        # change an icon later (launcher must be closed)
dockprofiles launch work
dockprofiles list --json
dockprofiles sync --json                           # after Firefox updates (exit 4 if one is open)
```

Then tell the user to open the launcher, right-click its Dock tile, and choose
Options, then Keep in Dock.

## Good to know

- `--profile-source copy[:PROFILE]` lists/copies from Firefox's own profile folder. If macOS answers "Operation not permitted", the user must allow their terminal app under System Settings > Privacy & Security (Files & Folders / App Management / Full Disk Access). Don't try to bypass it.
- The original profile is never modified. Copy and original diverge afterward.
- Profiles are stored outside `~/Library/Application Support` on purpose; never move them back.
- Launchers don't get Firefox updates: run `sync` after Firefox updates (or `autosync on`).
