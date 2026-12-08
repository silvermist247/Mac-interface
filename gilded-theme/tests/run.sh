#!/usr/bin/env bash
#
#  tests/run.sh — the safety net
#
#  The whole product promise is "fully reversible". That promise is only worth
#  anything if it is tested, so this harness does exactly that: it stands up a
#  fake macOS (stub binaries + a fake HOME), applies every phase that touches
#  persistent state, snapshots the result, reverts, and asserts the machine is
#  byte-identical to how it started.
#
#  Runs on Linux and macOS. Requires bash, awk, python3.
#
#    ./tests/run.sh            # all tests
#    ./tests/run.sh -v         # verbose
#
set -uo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd -- "$HERE/.." && pwd)"
VERBOSE=0
[[ ${1:-} == -v ]] && VERBOSE=1

PASS=0; FAIL=0; FAILED_NAMES=()

green() { printf '\033[32m%s\033[0m' "$*"; }
red()   { printf '\033[31m%s\033[0m' "$*"; }
dim()   { printf '\033[2m%s\033[0m'  "$*"; }

t() { # t <name> <command...>
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then
    PASS=$((PASS+1)); printf '  %s %s\n' "$(green '✓')" "$name"
  else
    FAIL=$((FAIL+1)); FAILED_NAMES+=("$name")
    printf '  %s %s\n' "$(red '✗')" "$name"
    (( VERBOSE )) && { echo "    cmd: $*"; "$@" 2>&1 | sed 's/^/    /' | head -20; }
  fi
}

assert_eq() { # assert_eq <desc> <expected> <actual>
  local d="$1" e="$2" a="$3"
  if [[ $e == "$a" ]]; then
    PASS=$((PASS+1)); printf '  %s %s\n' "$(green '✓')" "$d"
  else
    FAIL=$((FAIL+1)); FAILED_NAMES+=("$d")
    printf '  %s %s\n    expected: %s\n    actual:   %s\n' "$(red '✗')" "$d" "$e" "$a"
  fi
}

assert_contains() { # assert_contains <desc> <haystack> <needle>
  local d="$1" h="$2" n="$3"
  if [[ $h == *"$n"* ]]; then
    PASS=$((PASS+1)); printf '  %s %s\n' "$(green '✓')" "$d"
  else
    FAIL=$((FAIL+1)); FAILED_NAMES+=("$d")
    printf '  %s %s\n    missing: %s\n' "$(red '✗')" "$d" "$n"
  fi
}

# ─────────────────────────────────────────────────────────────────────────────
#  The fake macOS
# ─────────────────────────────────────────────────────────────────────────────
setup_sandbox() {
  SANDBOX=$(mktemp -d "${TMPDIR:-/tmp}/gilded-test.XXXXXX")
  export HOME="$SANDBOX/home"
  export FAKE_DEFAULTS="$SANDBOX/defaults"
  mkdir -p "$HOME" "$FAKE_DEFAULTS" "$SANDBOX/bin"

  # a defaults(1) that stores values as files — the smallest faithful model
  cat > "$SANDBOX/bin/defaults" <<'STUB'
#!/usr/bin/env bash
D="${FAKE_DEFAULTS:?}"; mkdir -p "$D"
cmd="$1"; shift
case "$cmd" in
  read)
    safe_d="${1//\//_}"; safe_k="${2//\//_}"; safe_k="${safe_k// /_}"
    f="$D/${safe_d}.${safe_k}"
    [[ -f $f ]] && { cat "$f"; exit 0; }
    exit 1 ;;
  write)
    d="$1"; k="$2"; shift 2
    # drop a -type flag if present (-bool -int -float -string), keep the payload
    case "${1:-}" in -bool|-int|-integer|-float|-string|-array|-dict|-array-add) shift ;; esac
    # sanitise the filename the same way a plist key is namespaced: spaces out
    safe_d="${d//\//_}"; safe_k="${k//\//_}"; safe_k="${safe_k// /_}"
    printf '%s\n' "$*" > "$D/${safe_d}.${safe_k}"
    exit 0 ;;
  delete)
    safe_d="${1//\//_}"; safe_k="${2//\//_}"; safe_k="${safe_k// /_}"
    rm -f "$D/${safe_d}.${safe_k}"; exit 0 ;;
  read-type) echo "Type is string"; exit 0 ;;
  *) exit 0 ;;
esac
STUB

  printf '#!/bin/sh\ncase "$1" in -m) echo arm64;; *) echo Darwin;; esac\n' > "$SANDBOX/bin/uname"
  printf '#!/bin/sh\necho "14.5"\n'                             > "$SANDBOX/bin/sw_vers"
  printf '#!/bin/sh\nexit 0\n'                                  > "$SANDBOX/bin/killall"
  printf '#!/bin/sh\nexit 0\n'                                  > "$SANDBOX/bin/launchctl"
  printf '#!/bin/sh\nexit 0\n'                                  > "$SANDBOX/bin/open"
  printf '#!/bin/sh\nexit 0\n'                                  > "$SANDBOX/bin/osascript"
  printf '#!/bin/sh\nexit 0\n'                                  > "$SANDBOX/bin/plutil"
  printf '#!/bin/sh\nexit 0\n'                                  > "$SANDBOX/bin/caffeinate"
  printf '#!/bin/sh\nexit 1\n'                                  > "$SANDBOX/bin/profiles"
  chmod +x "$SANDBOX/bin"/*

  export PATH="$SANDBOX/bin:$PATH"
  export SANDBOX
}

teardown_sandbox() {
  [[ -n ${SANDBOX:-} && -d $SANDBOX ]] && rm -rf "$SANDBOX"
}

# ─────────────────────────────────────────────────────────────────────────────
printf '\n  %s\n  %s\n\n' "$(dim 'The Gilded Edition · safety net')" \
  "$(dim '────────────────────────────────────────────')"

# ═════════════════════════════════════════════════════════════════════════════
#  1. every script parses
# ═════════════════════════════════════════════════════════════════════════════
printf '  %s\n' "$(dim 'syntax')"
for f in "$ROOT"/scripts/*.sh "$ROOT"/scripts/lib/common.sh "$ROOT"/install.sh "$ROOT"/bin/gilded; do
  t "parses $(basename "$f")" bash -n "$f"
done
t "scene canvas exists" test -f "$ROOT/scene/gilded-scene.html"

t "scene canvas JS parses" bash -c '
  command -v node >/dev/null 2>&1 || exit 0
  python3 -c "
import re, sys
src = open(sys.argv[1]).read()
m = re.search(r\"<script>(.*?)</script>\", src, re.S)
open(sys.argv[2], \"w\").write(m.group(1))
" "$1" /tmp/gilded-scene-check.js
  node --check /tmp/gilded-scene-check.js
' _ "$ROOT/scene/gilded-scene.html"

SCENE="$ROOT/scene/gilded-scene.html"
for spec in \
  "scene has a draggable lantern|lantern.dragging|function drawLantern|pointerdown" \
  "scene reveals through darkness|buildRoomGradient|drawDarkness" \
  "scene has falling snow|class Snowflake|reset(false)" \
  "scene degrades rather than stuttering|function adapt|4.2e6"
do
  IFS='|' read -r label p1 p2 p3 <<<"$spec"
  ok=1
  for pat in "$p1" "$p2" "$p3"; do
    [[ -n $pat ]] && { grep -q -- "$pat" "$SCENE" || ok=0; }
  done
  if (( ok )); then
    PASS=$((PASS+1)); printf '  %s %s\n' "$(green '✓')" "$label"
  else
    FAIL=$((FAIL+1)); FAILED_NAMES+=("$label")
    printf '  %s %s\n' "$(red '✗')" "$label"
  fi
done
if grep -q "MMXXV" "$SCENE"; then
  FAIL=$((FAIL+1)); FAILED_NAMES+=("scene has no MMXXV medallion")
  printf '  %s %s\n' "$(red '✗')" "scene has no MMXXV medallion"
else
  PASS=$((PASS+1)); printf '  %s %s\n' "$(green '✓')" "scene has no MMXXV medallion"
fi

t "scene locks to the four palette colours" bash -c '
  for c in 0B3B2E 6B1F2A C9A227 F4EFE4; do
    grep -qi "$c" "$1" || { echo "missing #$c"; exit 1; }
  done
' _ "$ROOT/scene/gilded-scene.html"

t "scene hosts the window-level trade-off honestly" bash -c '
  s="$1"
  grep -q "ignoresMouseEvents = !opts.interactive" "$s" || exit 1
  grep -q "windowLevel(interactive" "$s" || exit 1
  grep -q "canJoinAllSpaces" "$s" || exit 1
' _ "$ROOT/scene/main.swift"

t "scene script refuses to build without swiftc" bash -c '
  export PATH=/tmp/bare
  out=$("$1" build 2>&1)
  case $out in *"swiftc not found"*|*"Command Line Tools"*) exit 0 ;; *) echo "$out"; exit 1 ;; esac
' _ "$ROOT/scripts/gilded-scene.sh"

t "parses zsh/gilded.zsh structurally" python3 - "$ROOT/zsh/gilded.zsh" <<'PY'
import sys, re
src = open(sys.argv[1]).read()
d = 0
for i, line in enumerate(src.split('\n'), 1):
    s = line if not line.lstrip().startswith('#') else ''
    s = re.sub(r"\$?'[^']*'", "''", s)
    s = re.sub(r'"[^"]*"', '""', s)
    if re.match(r'\s*if\s', s): d += 1
    if re.match(r'\s*fi\s*$', s): d -= 1
    if d < 0: sys.exit(1)
sys.exit(0 if d == 0 else 1)
PY

# ═════════════════════════════════════════════════════════════════════════════
#  2. the journal round-trip — the product promise
# ═════════════════════════════════════════════════════════════════════════════
printf '\n  %s\n' "$(dim 'journal round-trip (the product promise)')"
setup_sandbox

# seed a few pre-existing values that the theme will overwrite
mkdir -p "$FAKE_DEFAULTS"
printf '1\n'                            > "$FAKE_DEFAULTS/com.apple.dock.autohide"
printf '0.752941 0.964706 0.678431 Green\n' > "$FAKE_DEFAULTS/NSGlobalDomain.AppleHighlightColor"
printf '48\n'                           > "$FAKE_DEFAULTS/com.apple.dock.tilesize"
# a file the theme will overwrite, with distinctive content
mkdir -p "$HOME/.zshrc.d"
printf 'export ORIGINAL=1\n' > "$HOME/.original-marker"

BEFORE_DEFAULTS=$(cd "$FAKE_DEFAULTS" && find . -type f | sort | xargs -r md5sum | sort)
BEFORE_HOME=$(cd "$HOME" && find . -type f -not -path './.gilded/*' | sort)

# apply everything that writes persistent state
t "chrome apply"      "$ROOT/scripts/gilded-chrome.sh" apply
t "sounds install"    "$ROOT/scripts/gilded-sounds.sh" --install
t "terminal install"  "$ROOT/scripts/gilded-terminal.sh" install

# the journal must exist and must have captured each pre-existing value
t "journal exists" test -f "$HOME/.gilded/manifest.tsv"
CAPTURED=$(awk -F'\t' '$2 == "__GILDED_ORIG__:com.apple.dock:autohide" {print $3}' "$HOME/.gilded/manifest.tsv")
assert_eq "captured a pre-existing Dock value" "CURRENT:1" "$CAPTURED"
CAPTURED=$(awk -F'\t' '$2 == "__GILDED_ORIG__:NSGlobalDomain:AppleHighlightColor" {print $3}' "$HOME/.gilded/manifest.tsv")
assert_contains "captured the pre-existing highlight" "$CAPTURED" "0.752941"
CAPTURED=$(awk -F'\t' '$2 == "__GILDED_ORIG__:com.apple.dock:tilesize" {print $3}' "$HOME/.gilded/manifest.tsv")
assert_eq "captured a pre-existing int" "CURRENT:48" "$CAPTURED"

# the theme must have actually changed them
assert_eq "dock autohide was applied" "true" "$(cat "$FAKE_DEFAULTS/com.apple.dock.autohide" 2>/dev/null)"
assert_contains "highlight was applied" "$(cat "$FAKE_DEFAULTS/NSGlobalDomain.AppleHighlightColor")" "0.7882 0.6353 0.1529"

# dry run must not change anything
BEFORE_DRY=$(cd "$FAKE_DEFAULTS" && find . -type f | sort | xargs -r md5sum | sort)
t "dry run exits 0" "$ROOT/scripts/gilded-revert.sh" --dry-run
AFTER_DRY=$(cd "$FAKE_DEFAULTS" && find . -type f | sort | xargs -r md5sum | sort)
assert_eq "dry run changed nothing" "$BEFORE_DRY" "$AFTER_DRY"

# now really revert
t "revert exits 0" "$ROOT/scripts/gilded-revert.sh"

assert_eq "dock autohide restored" "1" "$(cat "$FAKE_DEFAULTS/com.apple.dock.autohide" 2>/dev/null)"
assert_eq "tilesize restored" "48" "$(cat "$FAKE_DEFAULTS/com.apple.dock.tilesize" 2>/dev/null)"
assert_contains "highlight restored" "$(cat "$FAKE_DEFAULTS/NSGlobalDomain.AppleHighlightColor")" "0.752941"

# keys that did NOT exist before must be gone, not guessed
assert_eq "created key deleted (AppleAccentColor)" "" "$(cat "$FAKE_DEFAULTS/NSGlobalDomain.AppleAccentColor" 2>/dev/null)"
assert_eq "created key deleted (reduceTransparency)" "" "$(cat "$FAKE_DEFAULTS/com.apple.universalaccess.reduceTransparency" 2>/dev/null)"

# the sounds the theme installed must be gone
assert_eq "installed sounds removed" "0" "$(ls "$HOME/Library/Sounds" 2>/dev/null | wc -l | tr -d ' ')"

# and nothing else may have been touched
AFTER_HOME=$(cd "$HOME" && find . -type f -not -path './.gilded/*' | sort)
assert_eq "no stray files left behind" "$BEFORE_HOME" "$AFTER_HOME"

# reverting twice must be a no-op, not an error
t "revert is idempotent" "$ROOT/scripts/gilded-revert.sh"

teardown_sandbox

# ═════════════════════════════════════════════════════════════════════════════
#  3. pure functions
# ═════════════════════════════════════════════════════════════════════════════
printf '\n  %s\n' "$(dim 'pure functions')"

# colour maths
OUT=$(bash -c "source '$ROOT/scripts/lib/common.sh'; hex_to_rgb 'C9A227'; echo \"\$RED \$GREEN \$BLUE|\$RGB01\"")
assert_eq "hex_to_rgb splits correctly" "201 162 39|0.7882 0.6353 0.1529" "$OUT"

OUT=$(bash -c "source '$ROOT/scripts/lib/common.sh'; hex_to_rgb '0B3B2E'; echo \"\$RED \$GREEN \$BLUE\"")
assert_eq "hex_to_rgb handles leading zero" "11 59 46" "$OUT"

OUT=$(bash -c "source '$ROOT/scripts/lib/common.sh'; hex_to_rgba '0B3B2E' 0.6")
assert_eq "hex_to_rgba" "rgba(11,59,46,0.6)" "$OUT"

# the manifest must be append-or-replace, never duplicate
setup_sandbox
bash -c "source '$ROOT/scripts/lib/common.sh'; manifest_put defaults KEY1 'v1'; manifest_put defaults KEY1 'v2'"
LINES=$(grep -c 'KEY1' "$HOME/.gilded/manifest.tsv")
assert_eq "manifest_put replaces, not appends" "1" "$LINES"
VAL=$(grep 'KEY1' "$HOME/.gilded/manifest.tsv" | cut -f3)
assert_eq "manifest_put keeps the newest value" "v2" "$VAL"

# a key containing a tab must not corrupt the TSV
bash -c "source '$ROOT/scripts/lib/common.sh'; manifest_put defaults 'K	EY' 'a	b'"
COLS=$(awk -F'\t' 'NR>1 {print NF}' "$HOME/.gilded/manifest.tsv" | sort -u | tr '\n' ' ')
assert_eq "tabs are sanitised (3 columns always)" "3 " "$COLS"
teardown_sandbox

# countdown maths
OUT=$("$ROOT/scripts/gilded-countdown.sh" --flat)
assert_contains "countdown mentions Christmas" "$OUT" "Christmas"

OUT=$("$ROOT/scripts/gilded-countdown.sh" --plugin)
assert_contains "xbar plugin emits a colour" "$OUT" "color=#C9A227"
assert_contains "xbar plugin emits a separator" "$OUT" "---"

# ═════════════════════════════════════════════════════════════════════════════
#  4. generated assets
# ═════════════════════════════════════════════════════════════════════════════
printf '\n  %s\n' "$(dim 'generated assets')"

if command -v identify >/dev/null 2>&1 || command -v magick >/dev/null 2>&1; then
  ID=identify; command -v magick >/dev/null 2>&1 && ID="magick identify"
  for f in "$ROOT"/wallpapers/*.jpg; do
    [[ -f $f ]] || continue
    DIM=$($ID -format '%wx%h' "$f" 2>/dev/null)
    assert_eq "$(basename "$f") is 3840×2160" "3840x2160" "$DIM"
  done
  for f in "$ROOT"/icons/gilded-*.png; do
    [[ -f $f ]] || continue
    DIM=$($ID -format '%wx%h' "$f" 2>/dev/null)
    assert_eq "$(basename "$f") is 1024×1024" "1024x1024" "$DIM"
  done
else
  printf '  %s %s\n' "$(dim '–')" "ImageMagick absent — skipping image checks"
fi

for f in "$ROOT"/sounds/*.aiff; do
  [[ -f $f ]] || continue
  t "$(basename "$f") is a valid AIFF" python3 - "$f" <<'PY'
import sys, aifc, warnings
warnings.filterwarnings("ignore")
with aifc.open(sys.argv[1], "rb") as a:
    assert a.getnchannels() == 1
    assert a.getframerate() == 44100
    n = a.getnframes()
    assert 2.0 < n / 44100 < 3.5, n
    frames = a.readframes(n)
    # must have real signal and must end silent (faded)
    import struct
    vals = struct.unpack("<%dh" % (len(frames)//2), frames)
    assert max(abs(v) for v in vals) > 8000
    assert all(abs(v) < 400 for v in vals[-2000:])
PY
done

# the Terminal profile must be a linting plist with the right colours
t "Gilded.terminal is a valid plist" python3 - "$ROOT/config/Gilded.terminal" <<'PY'
import sys, plistlib
d = plistlib.load(open(sys.argv[1], "rb"))
assert d["name"] == "Gilded"
assert d["BackgroundColor"].hex() == "0a0908ffff", d["BackgroundColor"].hex()
assert d["ForegroundColor"].hex() == "f4efe4ffff"
assert d["CursorColor"].hex() == "c9a227ffff"
assert len(d["ANSIRedColor"]) == 5, len(d["ANSIRedColor"])  # 4x16-bit RGBA = 8 bytes of hex, but plistlib stores raw bytes
PY

# ═════════════════════════════════════════════════════════════════════════════
#  5. adversarial inputs
# ═════════════════════════════════════════════════════════════════════════════
setup_sandbox   # the CLI tests run install.sh, which needs fake Darwin
printf '\n  %s\n' "$(dim 'the gilded command')"

t "gilded help exits 0" bash -c "'$ROOT/bin/gilded' help >/dev/null 2>&1"
t "gilded help lists every verb" bash -c "
  out=\$('$ROOT/bin/gilded' help 2>&1)
  for v in install dry daypart festive retire countdown revert doctor; do
    case \$out in *\"gilded \$v\"*) ;; *) echo \"missing \$v\"; exit 1 ;; esac
  done"
t "gilded rejects an unknown verb" bash -c "
  ! '$ROOT/bin/gilded' not-a-verb >/dev/null 2>&1"
t "gilded status handles a Mac with no journal" bash -c "
  export HOME=\$(mktemp -d)
  out=\$('$ROOT/bin/gilded' 2>&1)
  case \$out in *'never been dressed'*) exit 0 ;; *) echo \"\$out\"; exit 1 ;; esac"
t "a dressed repo does not re-forge its art" bash -c "
  export HOME=\$(mktemp -d) FAKE_DEFAULTS=\$(mktemp -d)
  export PATH="$SANDBOX/bin:\$PATH"
  out=\$('$ROOT/install.sh' --all 2>&1)
  case \$out in *'nothing to forge'*) exit 0 ;; *) echo 'forced a re-render on a complete checkout'; exit 1 ;; esac"

t "an art-less checkout still forges what it can" bash -c "
  export HOME=\$(mktemp -d) FAKE_DEFAULTS=\$(mktemp -d)
  T=\$(mktemp -d); cp -r '$ROOT' \"\$T/repo\"
  rm -f \"\$T/repo\"/wallpapers/*.jpg \"\$T/repo\"/sounds/*.aiff
  # A PATH with the fake-Darwin stubs but deliberately no ImageMagick: the run
  # must warn, skip the walls, and still rebuild the bells.
  NB=\$(mktemp -d)
  for b in bash sh grep sed awk cat ls wc tr head tail cut date mkdir rm cp mv \
           chmod dirname basename python3 printf env mktemp find sort uniq tee touch; do
    p=\$(command -v \$b 2>/dev/null) && ln -sf \"\$p\" \"\$NB/\$b\"
  done
  out=\$(cd \"\$T/repo\" && PATH=\"$SANDBOX/bin:\$NB\" bash ./install.sh --all 2>&1)
  case \$out in *'ImageMagick not found'*) ;; *) echo 'no warning about the missing forge'; exit 1 ;; esac
  case \$out in *'synthesise bell alerts'*) exit 0 ;; *) echo 'skipped the bells too'; exit 1 ;; esac"

t "wallpaper prefers System Events over the dead legacy key" bash -c '
  # The legacy com.apple.desktop key is ignored by macOS 14+. If the script
  # reverts to writing it first, the desktop silently never changes.
  W="$1"
  grep -q "osascript_set_picture" "$W" || exit 1
  a=$(grep -n "osascript_set_picture \"\$img\"" "$W" | head -1 | cut -d: -f1)
  b=$(grep -n "com.apple.desktop Background" "$W" | grep -v "^8[0-9]:" | head -1 | cut -d: -f1)
  [[ -n "$a" && -n "$b" ]] || { echo "missing: a=$a b=$b"; exit 1; }
  # the osascript attempt must come before the FIRST legacy write, wherever it is
  first_write=$(grep -n "defaults write com.apple.desktop Background" "$W" | head -1 | cut -d: -f1)
  [[ -n "$first_write" ]] || exit 1
  [[ "$a" -lt "$first_write" ]] || { echo "osascript=$a legacy_write=$first_write"; exit 1; }
' _ "$ROOT/scripts/gilded-wallpaper.sh"

# ── the Tahoe lesson: exit code zero proves nothing. Every one of these
#    stubs returns success from osascript; only the readback tells the truth.
wallstub() { # wallstub <dir> <works|silent|denied>
  local sb="$1" mode="$2"
  cat > "$sb/bin/osascript" <<EOAS
#!/bin/sh
prog="\$*"; [ -t 0 ] || prog="\$prog\$(cat)"
case "\$prog" in
  *"get picture of desktop"*)
     [ -f "$sb/state" ] && cat "$sb/state" || echo "/System/Library/Desktop Pictures/Tahoe.heic" ;;
  *"set picture"*|*"set desktop picture"*)
     case "$mode" in
       works)  echo "$WANT" > "$sb/state" ;;
       silent) : ;;
       denied) exit 1 ;;
     esac ;;
esac
exit 0
EOAS
  chmod +x "$sb/bin/osascript"
}

wall_run() { # wall_run <mode> → runs set, prints output
  local mode="$1" sb; sb=$(mktemp -d)
  mkdir -p "$sb/bin" "$sb/home/.gilded/backups" "$sb/def"
  cp "$SANDBOX/bin/uname" "$SANDBOX/bin/sw_vers" "$SANDBOX/bin/killall" \
     "$SANDBOX/bin/plutil" "$SANDBOX/bin/open" "$SANDBOX/bin/launchctl" \
     "$SANDBOX/bin/defaults" "$sb/bin/" 2>/dev/null || true
  printf '#!/bin/sh\nexit 0\n' > "$sb/bin/launchctl"; chmod +x "$sb/bin/launchctl"
  WANT="$ROOT/wallpapers/gilded-evergreen-4k.jpg"
  wallstub "$sb" "$mode"
  HOME="$sb/home" FAKE_DEFAULTS="$sb/def" PATH="$sb/bin:/tmp/bare" \
    bash "$ROOT/scripts/gilded-wallpaper.sh" set evergreen 2>&1
}

# These call the local wall_run helper directly: `t` execs its arguments, so it
# cannot see a shell function, and a piped run loses the exit status.
printf '  %s\n' "$(dim 'wallpaper — the Tahoe no-op')"
check_wall() { # check_wall <mode> <expect-substring> <label>
  local mode="$1" want="$2" label="$3" out
  out=$(wall_run "$mode")
  if [[ $out == *"$want"* ]]; then
    PASS=$((PASS+1)); printf '  %s %s\n' "$(green '✓')" "$label"
  else
    FAIL=$((FAIL+1)); FAILED_NAMES+=("$label")
    printf '  %s %s\n' "$(red '✗')" "$label"
    printf '    expected to contain: %s\n    got: %s\n' "$want" "${out//$'\n'/ | }"
  fi
}
check_wall works  "verified on screen" "a real change is confirmed by reading the desktop back"
check_wall silent "not applied"       "a silent no-op is NOT reported as success"
check_wall denied "not applied"       "a denied permission is reported as a failure"

t "wallpaper set uses POSIX file, not a bare string" bash -c '
  grep -q "set picture to POSIX file" "$1" || exit 1
' _ "$ROOT/scripts/gilded-wallpaper.sh"

t "wallpaper diagnose reports when the theme is not on screen" bash -c '
  export HOME=$(mktemp -d) FAKE_DEFAULTS=$(mktemp -d)
  export PATH="$1/bin:$PATH"
  printf "%s\n" "#!/bin/sh" "prog=\"\$*\"; [ -t 0 ] || prog=\"\$prog\$(cat)\"" "case \"\$prog\" in *\"count desktops\"*) echo 1 ;; *\"picture of desktop\"*) echo \"/System/Library/Desktop Pictures/Sequoia.heic\" ;; esac" "exit 0" > "$1/bin/osascript"
  chmod +x "$1/bin/osascript"
  out=$("$2" diagnose 2>&1)
  case $out in *"NOT the theme"*) exit 0 ;; *) echo "$out"; exit 1 ;; esac
' _ "$SANDBOX" "$ROOT/scripts/gilded-wallpaper.sh"

t "wallpaper diagnose passes when the theme IS on screen" bash -c '
  export HOME=$(mktemp -d) FAKE_DEFAULTS=$(mktemp -d)
  export PATH="$1/bin:$PATH"
  printf "%s\n" "#!/bin/sh" "prog=\"\$*\"; [ -t 0 ] || prog=\"\$prog\$(cat)\"" "case \"\$prog\" in *\"count desktops\"*) echo 1 ;; *\"picture of desktop\"*) echo \"$3\" ;; esac" "exit 0" > "$1/bin/osascript"
  chmod +x "$1/bin/osascript"
  out=$("$2" diagnose 2>&1)
  case $out in *"the theme is on screen"*) exit 0 ;; *) echo "$out"; exit 1 ;; esac
' _ "$SANDBOX" "$ROOT/scripts/gilded-wallpaper.sh" "$ROOT/wallpapers/gilded-evergreen-4k.jpg"

t "install.sh accepts --force" bash -c "
  out=\$('$ROOT/install.sh' --force --dry-run 2>&1)
  case \$out in *'unknown argument'*) exit 1 ;; *) exit 0 ;; esac"

t "gilded countdown agrees with the plugin" bash -c "
  export HOME=\$(mktemp -d) PATH='$SANDBOX/bin:\$PATH'
  a=\$('$ROOT/bin/gilded' countdown 2>&1 | tr -dc '0-9' | head -c 4)
  b=\$('$ROOT/scripts/gilded-countdown.sh' 2>&1 | tr -dc '0-9' | head -c 4)
  [[ \$a == \$b ]] || { echo \"cli=\$a plugin=\$b\"; exit 1; }"

printf '\n  %s\n' "$(dim 'adversarial inputs')"

t "revert on a never-dressed Mac is clean" bash -c "
  export HOME=\$(mktemp -d) FAKE_DEFAULTS=\$(mktemp -d)
  export PATH="$SANDBOX/bin:\$PATH"
  '$ROOT/scripts/gilded-revert.sh' >/dev/null 2>&1"

t "installer rejects a bogus flag" bash -c "'$ROOT/install.sh' --not-a-flag 2>&1 | grep -q 'unknown argument'"

t "assets rejects a bogus size" bash -c "'$ROOT/scripts/gilded-assets.sh' --size nope 2>&1 | grep -q 'unknown --size'"

t "wallpaper refuses a style with no art" bash -c "
  export HOME=\$(mktemp -d) FAKE_DEFAULTS=\$(mktemp -d)
  cd '$ROOT' && mv wallpapers/../wallpapers /tmp/wp-backup-\$\$ 2>/dev/null
  '$ROOT/scripts/gilded-wallpaper.sh' set nonexistent 2>&1 | grep -q 'no nonexistent'
  rc=\$?
  mv /tmp/wp-backup-\$\$ wallpapers 2>/dev/null
  exit \$rc"

t "revert survives a truncated journal" bash -c "
  export HOME=\$(mktemp -d) FAKE_DEFAULTS=\$(mktemp -d)
  export PATH="$SANDBOX/bin:\$PATH"
  mkdir -p \$HOME/.gilded
  printf 'defaults\t__GILDED_ORIG__:NSGlobalDomain:NoSuchKey\tCURRENT:__ABSENT__\n' > \$HOME/.gilded/manifest.tsv
  '$ROOT/scripts/gilded-revert.sh' >/dev/null 2>&1"

t "revert survives a malformed journal line" bash -c "
  export HOME=\$(mktemp -d) FAKE_DEFAULTS=\$(mktemp -d)
  export PATH="$SANDBOX/bin:\$PATH"
  mkdir -p \$HOME/.gilded
  printf 'garbage\n\ndefaults\n' > \$HOME/.gilded/manifest.tsv
  '$ROOT/scripts/gilded-revert.sh' >/dev/null 2>&1"

# ═════════════════════════════════════════════════════════════════════════════
#  summary
# ═════════════════════════════════════════════════════════════════════════════
printf '\n  %s\n' "$(dim '────────────────────────────────────────────')"
if (( FAIL == 0 )); then
  printf '  %s  %d passed, 0 failed\n\n' "$(green 'PASS')" "$PASS"
  exit 0
else
  printf '  %s  %d passed, %s\n' "$(red 'FAIL')" "$PASS" "$(red "$FAIL failed")"
  for n in "${FAILED_NAMES[@]}"; do printf '         · %s\n' "$n"; done
  printf '\n'
  exit 1
fi
