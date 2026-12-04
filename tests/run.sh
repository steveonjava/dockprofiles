#!/bin/sh
# dockprofiles test suite. macOS only (uses codesign, sips, iconutil, PlistBuddy).
# No dependencies: plain sh. Runs against a stub Firefox.app in a throwaway HOME,
# never touching the real Firefox, its profiles, or your real HOME.
#   sh tests/run.sh
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
DP="$HERE/../dockprofiles"
PLB=/usr/libexec/PlistBuddy
T=$(mktemp -d "${TMPDIR:-/tmp}/dp-tests.XXXXXX")
trap 'rm -rf "$T"' EXIT

PASS=0 FAIL=0
ok()   { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }
check() { # DESC CMD...
  d=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi
}
eq() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected '$3', got '$2')"; fi; }
contains() { case $2 in *"$3"*) ok "$1" ;; *) bad "$1 (missing '$3' in: $2)" ;; esac; }

# fresh sandbox: sets HOME, stub Firefox, fake Firefox support dir
setup() {
  rm -rf "${T:?}/home"; mkdir -p "$T/home/Applications" "$T/ffsupport/Profiles"
  HOME="$T/home"; export HOME
  DP_FIREFOX_SUPPORT="$T/ffsupport"; export DP_FIREFOX_SUPPORT
  unset DP_CONFIG_DIR
  APP="$T/Firefox.app"; mk_stub "$APP" 100.0
}

mk_stub() { # DIR VERSION
  rm -rf "$1"; mkdir -p "$1/Contents/MacOS" "$1/Contents/Resources/en.lproj"
  [ -f "$T/base.icns" ] || {
    printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==' | base64 -D >"$T/px.png"
    sips -z 512 512 "$T/px.png" --out "$T/base.png" >/dev/null 2>&1
    sips -s format icns "$T/base.png" --out "$T/base.icns" >/dev/null 2>&1
  }
  cp "$T/base.icns" "$1/Contents/Resources/firefox.icns"
  printf '#!/bin/sh\nsleep 20\n' >"$1/Contents/MacOS/firefox"; chmod +x "$1/Contents/MacOS/firefox"
  cat >"$1/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>firefox</string>
<key>CFBundleIdentifier</key><string>org.mozilla.firefox</string>
<key>CFBundleName</key><string>Firefox</string>
<key>CFBundleIconFile</key><string>firefox.icns</string>
<key>CFBundleIconName</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$2</string>
<key>LSEnvironment</key><dict><key>MallocNanoZone</key><string>0</string></dict>
</dict></plist>
EOF
}

dp() { sh "$DP" "$@" </dev/null; } # never a TTY on stdin; --yes also disables /dev/tty prompts

# ------------------------------------------------------------------------
echo "basics"
setup
eq "version" "$(dp version)" "dockprofiles 0.2.1"
dp help >/dev/null 2>&1; eq "help exits 0" $? 0
dp bogus >/dev/null 2>&1; eq "unknown command exits 2" $? 2
dp add >/dev/null 2>&1; eq "add before init exits 1" $? 1
out=$(dp add --json 2>/dev/null); contains "json error shape" "$out" '"ok":false'
dp --nope >/dev/null 2>&1; eq "unknown option exits 2" $? 2
dp init --yes --root >/dev/null 2>&1; eq "option missing value exits 2" $? 2

echo "init"
setup
out=$(dp init --yes --app "$APP" --json 2>/dev/null)
contains "init json" "$out" '"ok":true'
check "config written" test -f "$HOME/.config/dockprofiles/config"
check "default root created (~/DockProfiles)" test -f "$HOME/DockProfiles/.dockprofiles-root"
setup; mkdir -p "$HOME/DockProfiles"; echo x >"$HOME/DockProfiles/other"
dp init --yes --app "$APP" >/dev/null 2>&1
check "conflicting default root avoided" test -f "$HOME/DockProfiles-1/.dockprofiles-root"
check "existing folder untouched" test -f "$HOME/DockProfiles/other"
setup; out=$(dp init --yes --app "$APP" --root "$T/custom" 2>&1); check "custom root honored" test -d "$T/custom"
setup; dp init --yes --app "$APP" --dry-run >/dev/null 2>&1
check "init --dry-run writes nothing" test ! -e "$HOME/.config/dockprofiles/config"
dp init --yes --app /nonexistent >/dev/null 2>&1; eq "bad --app exits 1" $? 1

echo "add (fresh)"
setup; dp init --yes --app "$APP" >/dev/null 2>&1
out=$(dp add work --yes --profile-source fresh --json 2>/dev/null)
contains "add json" "$out" '"name":"work"'
L="$HOME/Applications/DockProfiles/Firefox.app work.app"
LP="$HOME/Applications/DockProfiles/Firefox work.app"
[ -d "$LP" ] && L=$LP
check "launcher bundle exists" test -d "$L"
P="$L/Contents/Info.plist"
eq "bundle id" "$($PLB -c 'Print :CFBundleIdentifier' "$P")" "local.dockprofiles.work"
eq "label" "$($PLB -c 'Print :CFBundleName' "$P")" "Firefox work"
eq "profile selector" "$($PLB -c 'Print :LSEnvironment:XRE_PROFILE_PATH' "$P")" "$HOME/DockProfiles/work"
eq "existing LSEnvironment key kept" "$($PLB -c 'Print :LSEnvironment:MallocNanoZone' "$P")" "0"
"$PLB" -c 'Print :CFBundleIconName' "$P" >/dev/null 2>&1; eq "CFBundleIconName removed" $? 1
check "profile dir created" test -d "$HOME/DockProfiles/work"
check "signature valid" codesign --verify --deep "$L"
check "updates disabled in clone" grep -q DisableAppUpdate "$L/Contents/Resources/distribution/policies.json"
check "icon replaced (differs from source)" sh -c "! cmp -s '$APP/Contents/Resources/firefox.icns' '$L/Contents/Resources/firefox.icns'"
check "dock label strings are UTF-16" sh -c "file '$L/Contents/Resources/en.lproj/InfoPlist.strings' | grep -q UTF-16"
check "source app untouched" sh -c "[ \"\$($PLB -c 'Print :CFBundleIdentifier' '$APP/Contents/Info.plist')\" = org.mozilla.firefox ]"
dp add work --yes --profile-source fresh >/dev/null 2>&1; eq "duplicate name exits 1" $? 1
dp add 'bad/name' --yes >/dev/null 2>&1; eq "invalid name exits 2" $? 2
dp add 'x' --yes --icon /nonexistent.png --profile-source fresh >/dev/null 2>&1; eq "missing icon file exits 2" $? 2
dp add kid --yes --dry-run --profile-source fresh >/dev/null 2>&1
check "add --dry-run builds nothing" test ! -d "$HOME/DockProfiles/kid"
dp add kid --yes --profile-source fresh --icon "$T/base.png" >/dev/null 2>&1
check "user PNG icon accepted" test -d "$HOME/Applications/DockProfiles/Firefox kid.app"
dp add i --yes --profile-source fresh --icon "$T/base.icns" >/dev/null 2>&1
check "user ICNS icon accepted" test -d "$HOME/Applications/DockProfiles/Firefox i.app"

echo "add (copy existing profile)"
setup; dp init --yes --app "$APP" >/dev/null 2>&1
mkdir -p "$T/ffsupport/Profiles/abc.src/sub"
echo data >"$T/ffsupport/Profiles/abc.src/places.sqlite"; echo s >"$T/ffsupport/Profiles/abc.src/sub/f"
echo l >"$T/ffsupport/Profiles/abc.src/.parentlock"; ln -s "ip:+1" "$T/ffsupport/Profiles/abc.src/lock"
cat >"$T/ffsupport/profiles.ini" <<EOF
[Profile0]
Name=src
IsRelative=1
Path=Profiles/abc.src

[Profile1]
Name=abs
IsRelative=0
Path=$T/abs-profile
EOF
mkdir -p "$T/abs-profile"; echo a >"$T/abs-profile/prefs.js"
before=$(find "$T/ffsupport/Profiles/abc.src" -type f -o -type l | sort | xargs ls -ld 2>/dev/null | awk '{print $NF}' | tr '\n' ' ')
dp add copied --yes --profile-source copy:src >/dev/null 2>&1; eq "copy succeeds" $? 0
check "files copied" test -f "$HOME/DockProfiles/copied/sub/f"
check "lock files not copied" sh -c "[ ! -e '$HOME/DockProfiles/copied/.parentlock' ] && [ ! -L '$HOME/DockProfiles/copied/lock' ]"
check "original untouched" test -f "$T/ffsupport/Profiles/abc.src/places.sqlite"
after=$(find "$T/ffsupport/Profiles/abc.src" -type f -o -type l | sort | xargs ls -ld 2>/dev/null | awk '{print $NF}' | tr '\n' ' ')
eq "original file set unchanged" "$after" "$before"
dp add absolute --yes --profile-source copy:abs >/dev/null 2>&1
check "absolute-path (IsRelative=0) profile copied" test -f "$HOME/DockProfiles/absolute/prefs.js"
dp add nope --yes --profile-source copy:missing >/dev/null 2>&1; eq "unknown source profile exits 2" $? 2
dp add weird --yes --profile-source bogus >/dev/null 2>&1; eq "bad --profile-source exits 2" $? 2
mkdir -p "$HOME/DockProfiles/full"; echo x >"$HOME/DockProfiles/full/x"
dp add full --yes --profile-source copy:src >/dev/null 2>&1; eq "non-empty destination refused" $? 1

echo "list / sync / doctor"
setup; dp init --yes --app "$APP" >/dev/null 2>&1; dp add work --yes --profile-source fresh >/dev/null 2>&1
out=$(dp list --json 2>/dev/null); contains "list json" "$out" '"status":"current"'
dp doctor >/dev/null 2>&1; eq "doctor ok when current" $? 0
out=$(dp sync --json 2>/dev/null); contains "sync skips current" "$out" '"result":"current"'
mk_stub "$APP" 101.0
out=$(dp list --json 2>/dev/null); contains "list shows stale after Firefox update" "$out" '"status":"stale"'
dp doctor >/dev/null 2>&1; eq "doctor warns when stale (exit 3)" $? 3
out=$(dp sync --dry-run --json 2>/dev/null); contains "sync --dry-run reports" "$out" 'would-rebuild'
LP="$HOME/Applications/DockProfiles/Firefox work.app"
eq "dry-run changed nothing" "$($PLB -c 'Print :DockProfilesSourceVersion' "$LP/Contents/Info.plist")" "100.0"
out=$(dp sync --json 2>/dev/null); contains "sync rebuilds" "$out" '"result":"rebuilt"'
eq "marker updated" "$($PLB -c 'Print :DockProfilesSourceVersion' "$LP/Contents/Info.plist")" "101.0"
eq "identity kept after sync" "$($PLB -c 'Print :CFBundleIdentifier' "$LP/Contents/Info.plist")" "local.dockprofiles.work"
check "signature valid after sync" codesign --verify --deep "$LP"
dp doctor >/dev/null 2>&1; eq "doctor ok after sync" $? 0
mkdir -p "$HOME/Applications/Firefox work.app/Contents"
dp doctor >/dev/null 2>&1; eq "doctor warns on same-named app (exit 3)" $? 3
out=$(dp doctor --json 2>/dev/null); contains "doctor json names the collision" "$out" "another app is also named 'Firefox work'"
out=$(dp doctor 2>&1); contains "doctor message lists the other app" "$out" "$HOME/Applications/Firefox work.app"
rm -rf "$HOME/Applications/Firefox work.app"
dp doctor >/dev/null 2>&1; eq "doctor ok once the twin is gone" $? 0
mk_stub "$APP" 102.0
"$LP/Contents/MacOS/firefox" & fpid=$!; sleep 1
dp sync >/dev/null 2>&1; eq "sync skips running launcher (exit 4)" $? 4
kill "$fpid" 2>/dev/null; wait "$fpid" 2>/dev/null
rm -rf "$HOME/DockProfiles/work"
dp doctor >/dev/null 2>&1; eq "doctor fails on missing profile (exit 1)" $? 1

echo "remove"
setup; dp init --yes --app "$APP" >/dev/null 2>&1; dp add a --yes --profile-source fresh >/dev/null 2>&1; dp add b --yes --profile-source fresh >/dev/null 2>&1
echo keep >"$HOME/DockProfiles/a/keep"
dp remove a >/dev/null 2>&1; eq "remove succeeds" $? 0
check "launcher gone" test ! -d "$HOME/Applications/DockProfiles/Firefox a.app"
check "profile data kept by default" test -f "$HOME/DockProfiles/a/keep"
dp remove b --delete-profile --yes >/dev/null 2>&1
check "--delete-profile deletes data" test ! -d "$HOME/DockProfiles/b"
dp remove ghost >/dev/null 2>&1; eq "remove unknown exits 1" $? 1

echo "icon"
setup; dp init --yes --app "$APP" >/dev/null 2>&1; dp add work --yes --profile-source fresh >/dev/null 2>&1
LP="$HOME/Applications/DockProfiles/Firefox work.app"; LI="$LP/Contents/Resources/firefox.icns"
sips -z 256 256 "$T/base.png" --out "$T/custom.png" >/dev/null 2>&1; sips -s format icns "$T/custom.png" --out "$T/custom.icns" >/dev/null 2>&1
cp "$LI" "$T/auto-before.icns"
out=$(dp icon work "$T/custom.icns" --json 2>/dev/null); contains "icon json" "$out" '"ok":true'
check "launcher icon is the custom .icns" cmp -s "$T/custom.icns" "$LI"
check "icon cached for sync" cmp -s "$T/custom.icns" "$HOME/.config/dockprofiles/icons/work.icns"
check "signature valid after icon change" codesign --verify --deep "$LP"
eq "identity kept after icon change" "$($PLB -c 'Print :CFBundleIdentifier' "$LP/Contents/Info.plist")" "local.dockprofiles.work"
eq "profile selector kept" "$($PLB -c 'Print :LSEnvironment:XRE_PROFILE_PATH' "$LP/Contents/Info.plist")" "$HOME/DockProfiles/work"
dp sync --force >/dev/null 2>&1
check "custom icon survives sync" cmp -s "$T/custom.icns" "$LI"
dp icon work "$T/custom.png" >/dev/null 2>&1; eq "png accepted" $? 0
cp "$LI" "$T/after-png.icns"
dp icon work /nonexistent.png >/dev/null 2>&1; eq "missing file exits 2" $? 2
check "failed change left the old icon" cmp -s "$T/after-png.icns" "$LI"
printf 'not an image' >"$T/bad.png"; dp icon work "$T/bad.png" >/dev/null 2>&1; eq "corrupt image exits non-zero" $? 1
check "corrupt image left launcher intact" codesign --verify --deep "$LP"
dp icon work --dry-run "$T/custom.icns" >/dev/null 2>&1
check "icon --dry-run changes nothing" cmp -s "$T/after-png.icns" "$LI"
dp icon work auto >/dev/null 2>&1; eq "auto regenerates" $? 0
check "auto differs from custom" sh -c "! cmp -s '$T/custom.icns' '$LI'"
dp icon ghost "$T/custom.icns" >/dev/null 2>&1; eq "unknown launcher exits 1" $? 1
dp icon >/dev/null 2>&1; eq "no name exits 2" $? 2
"$LP/Contents/MacOS/firefox" & fpid=$!; sleep 1
dp icon work "$T/custom.icns" >/dev/null 2>&1; eq "icon refuses running launcher (exit 4)" $? 4
kill "$fpid" 2>/dev/null; wait "$fpid" 2>/dev/null

echo "install"
setup; out=$(dp install --prefix "$T/bin" 2>/dev/null)
check "install copies the tool" test -x "$T/bin/dockprofiles"
eq "installed tool runs" "$(sh "$T/bin/dockprofiles" version)" "dockprofiles 0.2.1"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
