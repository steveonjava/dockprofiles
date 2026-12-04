# How dockprofiles works

## The problem

On macOS the Dock icon, the Cmd-Tab entry and the app name belong to the **app
bundle** a process runs from, not to individual windows. Firefox runs every profile
from the same `Firefox.app`, so every profile shows the same icon. There is no
supported per-profile icon ([open Mozilla Connect request][req]), and nothing
outside the process can change another app's running Dock icon.

[req]: https://connect.mozilla.org/t5/ideas/macos-per-profile-dock-icons-that-launch-the-correct-profile/idi-p/129079

## What was ruled out

- **Launcher apps that run `open -a Firefox.app --args -P name`** (the common
  setup). The launcher has its own icon, but the running process is Firefox.app,
  so the Dock shows Firefox's icon.
- **A thin bundle that `exec`s into Firefox's binary** (the design of older
  projects). Tested: after `exec`, LaunchServices registers the process as
  `org.mozilla.firefox` at `/Applications/Firefox.app`, so the Dock shows
  Firefox's icon again.
- **Data-path tricks that keep one Firefox.app.** Nothing can give the one app a
  per-profile identity.

## What works: one clone per profile

Each launcher is `cp -cR /Applications/Firefox.app <launcher>.app` (APFS
copy-on-write, so almost free) with:

| Change | Why |
|---|---|
| New `CFBundleIdentifier` (`local.dockprofiles.<name>`) | A separate app identity for macOS |
| `CFBundleName` / `CFBundleDisplayName`, plus `en.lproj/InfoPlist.strings` | Firefox's localized strings file overrides the name in the Dock, so it is rewritten (UTF-16) |
| Replaced `firefox.icns`, and `CFBundleIconName` deleted | The asset catalog referenced by `CFBundleIconName` would otherwise win on newer macOS |
| `LSEnvironment` -> `XRE_PROFILE_PATH=<root>/<name>` | Selects the profile on every launch, with no arguments (see below) |
| `distribution/policies.json` with `DisableAppUpdate` | `dockprofiles sync` is the only update path |
| `DockProfiles*` marker keys | All state is derived from the bundle: no database to drift |
| `codesign --force --deep --sign -` | Ad-hoc signature, valid after editing the bundle |

### Selecting the profile: `XRE_PROFILE_PATH`

A Dock pin or double-click launches the bundle with **no arguments**, so `-P name`
can't be relied on. A clone is also a separate "install" in Firefox's terms: with
no profile selected, it creates its own `default-release-N` profile, which is
what happened in early testing.

Setting `XRE_PROFILE_PATH` in the bundle's `LSEnvironment` makes Firefox open
exactly that folder. Verified (macOS 27.2.1, Firefox 161):

- A no-argument `open -n` of the clone held only the intended profile folder.
- LaunchServices reported the clone's own bundle ID and path.
- Firefox's `profiles.ini` and `installs.ini` were byte-identical before and
  after, and no files under `~/Library/Application Support/Firefox` were opened.

### Why profiles live outside `~/Library/Application Support`

macOS blocks an app from reading another app's data in `~/Library/Application
Support/<name>` unless it is the owner. A clone (different bundle ID, ad-hoc
signature) is a stranger to `Application Support/Firefox`, so macOS prompts or
denies. Storing profiles under `~/DockProfiles` (default) avoids that entirely.
Only `add --profile-source copy` reads Firefox's own folder, and only from your
terminal.

## Updates

Firefox updates `/Applications/Firefox.app` in place; clones keep their old copy.
`sync` compares each launcher's recorded source version with the installed one and
rebuilds any that differ, keeping the same identity, profile and cached icon
(`~/.config/dockprofiles/icons/`). It skips launchers that are running (exit 4).
`autosync on` installs a launchd agent that watches Firefox's `Info.plist` and
runs `sync --quiet`.

## Default icons

With no `--icon`, the icon is generated with tools every Mac has: `osascript`
(JavaScript for Automation) rotates the hue of Firefox's own icon by an angle
derived from the profile name and draws a badge with its first letter, then
`sips` and `iconutil` produce the `.icns`. If that fails, the tool warns and
falls back to Firefox's own icon.

## Reporting results

If you try another macOS or Firefox version, `dockprofiles doctor --json` and the
output of `sw_vers` plus the Firefox version make a useful report.
