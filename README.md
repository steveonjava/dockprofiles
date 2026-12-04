# dockprofiles

**macOS only.** Firefox has no per-profile Dock icon on macOS: every profile
window shows the same Firefox icon, so you can't tell your work, personal and
other windows apart in the Dock or Cmd-Tab. `dockprofiles` fixes that. It builds
one lightweight launcher per Firefox profile, each with its own name and icon, so
each profile gets its own Dock tile and its own Cmd-Tab entry.

It is a single POSIX shell script with no dependencies. Run it straight from
`curl`, or install it locally. It is built to be driven by people and by coding
agents alike (flags for every prompt, `--json` output, stable exit codes).

> Not affiliated with or endorsed by Mozilla. "Firefox" is a trademark of the
> Mozilla Foundation. dockprofiles ships no Mozilla code or artwork: it clones the
> Firefox you already have installed.

## Quick start

No install needed. This starts a short wizard:

```sh
curl -fsSL https://raw.githubusercontent.com/steveonjava/dockprofiles/main/dockprofiles | sh -s -- init
```

The wizard asks:

1. Which Firefox to use (if you have several).
2. **Where to keep profile folders.** Default `~/DockProfiles`, or the next free
   name if that one is already taken.
3. For each profile: a name, then **copy one of your existing Firefox profiles or
   start fresh**. Copying never modifies or moves the original.
4. An icon: your own `.icns`/`.png`, or `auto` for a generated colored icon.

Then open the launcher and right-click its Dock tile, then Options, then Keep in Dock.

To keep it around, install it (optional):

```sh
curl -fsSL https://raw.githubusercontent.com/steveonjava/dockprofiles/main/install.sh | sh
dockprofiles add work
```

## Commands

| Command | What it does |
|---|---|
| `init` | First-run setup (wizard, or `--root`, `--app` flags); can add a profile too |
| `add NAME` | Create a launcher. `--profile-source fresh\|copy[:PROFILE]`, `--icon FILE\|auto`, `--label TEXT` |
| `list` | Show launchers and whether they match the installed Firefox |
| `launch NAME` | Open a launcher |
| `sync [NAME]` | Rebuild launchers after Firefox updated (`--force` always rebuilds) |
| `icon NAME [FILE\|auto]` | Change a launcher's icon in place (`.icns`, or a square `.png`; `auto` regenerates the colored default). The launcher must be closed |
| `remove NAME` | Remove a launcher; `--delete-profile` also deletes its data |
| `doctor` | Check the setup, including other apps that share a launcher's name (link routers resolve apps by name). Exit 3 on warnings, 1 on failures |
| `autosync on\|off\|status` | Optional launchd agent that runs `sync` when Firefox updates |
| `install [--prefix DIR]` | Copy the tool to `~/.local/bin` |

Global options: `--json`, `-y/--yes`, `-n/--dry-run`, `-q/--quiet`, `--root DIR`,
`--apps-dir DIR`, `--app PATH`. Exit codes: `0` ok, `1` error, `2` usage, `3`
warnings (doctor), `4` precondition (a profile or launcher is running).

Everything the wizard asks has a flag. **Nothing ever blocks on a prompt without
a terminal.** Missing input is an error that says what to pass:

```sh
dockprofiles add work --yes --profile-source copy:default-release --icon auto --json
```

## How it works (short version)

Each launcher is an APFS copy-on-write clone of your `Firefox.app` (nearly free
on disk) with its own bundle identifier, name, icon and an ad-hoc signature, so
macOS treats it as a separate app with its own Dock identity. The clone selects
its profile through an environment variable in its `Info.plist`
(`LSEnvironment`), so it opens the right profile however it is launched: Dock
pin, double-click, `open`. Profiles live outside `~/Library/Application Support`,
which macOS protects from other apps, so launchers need no special permissions.

Full details, and what was ruled out, are in [docs/how-it-works.md](docs/how-it-works.md).

## Keeping launchers current

Clones are separate copies, so they don't get Firefox's own updates. Self-update
is switched off inside them. After Firefox updates, run `dockprofiles sync` (it
skips launchers that are open), or enable `dockprofiles autosync on` to have a
launchd agent do it. `dockprofiles doctor` tells you when a launcher is stale.
An old launcher opening a profile that a newer Firefox already used can refuse
to start it, so don't skip the sync.

## Things to know

- **Copies diverge.** When you copy an existing profile, the copy and the
  original are independent from then on. Firefox Sync keeps accounts in step, but
  local-only data (tabs, some settings) will drift.
- **Permissions are per launcher.** Camera, microphone and notification grants
  belong to each launcher's bundle ID, and may be asked for again after `sync`
  rebuilds it.
- **Reading your existing profiles needs terminal access.** Only the *copy* step
  reads `~/Library/Application Support/Firefox`. If macOS blocks it, `dockprofiles`
  tells you which Settings pane to allow your terminal in.
- **Tested** on macOS 27.2.1 with Firefox 161, Apple silicon. Reports from other
  versions are welcome.

## Development

```sh
sh tests/run.sh      # builds a stub Firefox.app in a temp HOME; never touches yours
shellcheck -s sh dockprofiles tests/run.sh
```

See [AGENTS.md](AGENTS.md) for conventions. MIT licensed.
