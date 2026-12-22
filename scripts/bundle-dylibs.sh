#!/bin/bash
# Bundle non-system dylibs (FFmpeg, SRT, …) into HongMix.app/Contents/Frameworks and rewrite
# every load path to be bundle-relative, so the app runs on a Mac without the build tree.
#   bash scripts/bundle-dylibs.sh [app-path] [sign-id]
# Idempotent: safe to run on a freshly built app or on an already bundled one.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
APP="${1:-build/cli/HongMix.app}"
SIGN_ID="${2:--}"
FW="$APP/Contents/Frameworks"
MAIN="$APP/Contents/MacOS/HongMix"
BS="$APP/Contents/Helpers/HongMix Backstage.app/Contents/MacOS/HongMix Backstage"
[ -x "$MAIN" ] || { echo "bundle-dylibs: no app at $APP"; exit 1; }
mkdir -p "$FW"

SEARCH=("$ROOT/build/ffmpeg-lgpl/lib" "$ROOT/build/srt/lib" "/opt/homebrew/opt/srt/lib" "/opt/homebrew/lib" "/usr/local/lib")
find_lib() {
  local base="$1" d
  for d in "${SEARCH[@]}"; do
    [ -f "$d/$base" ] && { echo "$d/$base"; return 0; }
  done
  return 1
}
is_sys() { case "$1" in /System/*|/usr/lib/*) return 0 ;; *) return 1 ;; esac }

TODO="$(mktemp)"; SEEN="$(mktemp)"
trap 'rm -f "$TODO" "$SEEN"' EXIT
echo "$MAIN" >> "$TODO"
[ -f "$BS" ] && echo "$BS" >> "$TODO"

# 1. Copy every non-system dependency (transitively) into Frameworks.
while IFS= read -r bin <&3; do
  [ -f "$bin" ] || continue
  while read -r dep; do
    [ -z "$dep" ] && continue
    is_sys "$dep" && continue
    base="$(basename "$dep")"
    [ "$base" = "$(basename "$bin")" ] && continue   # a dylib's own id line
    if [ ! -f "$FW/$base" ]; then
      case "$dep" in
        @*) src="$(find_lib "$base")" || { echo "bundle-dylibs: $base not found (needed by $(basename "$bin"))"; exit 1; } ;;
        *)  src="$dep"; [ -f "$src" ] || src="$(find_lib "$base")" || { echo "bundle-dylibs: $base not found (needed by $(basename "$bin"))"; exit 1; } ;;
      esac
      cp "$src" "$FW/$base"; chmod u+w "$FW/$base"
    fi
    if ! grep -qx "$FW/$base" "$SEEN"; then
      echo "$FW/$base" >> "$SEEN"; echo "$FW/$base" >> "$TODO"
    fi
  done < <(otool -L "$bin" | awk '/^\t/{print $1}')
done 3< "$TODO"

# 2. App binary: absolute deps -> @executable_path/../Frameworks/<name>; only that rpath left.
rewrite_exe() {
  local bin="$1" rel="$2"
  [ -f "$bin" ] || return 0
  local changed=0 dep base
  while read -r dep; do
    is_sys "$dep" && continue
    case "$dep" in @*) continue ;; esac
    base="$(basename "$dep")"
    install_name_tool -change "$dep" "@executable_path/$rel$base" "$bin" 2>/dev/null && changed=1
  done < <(otool -L "$bin" | awk '/^\t/{print $1}')
  # exactly one @executable_path rpath, no build-machine rpaths
  local rp="@executable_path/$rel"
  while [ "$(otool -l "$bin" | grep -c "path $rp ")" -gt 0 ]; do
    install_name_tool -delete_rpath "$rp" "$bin" 2>/dev/null || break
  done
  install_name_tool -add_rpath "$rp" "$bin"
  for r in $(otool -l "$bin" | awk '/LC_RPATH/{getline; getline; print $2}' | grep -v '^@'); do
    install_name_tool -delete_rpath "$r" "$bin" 2>/dev/null || true
  done
  codesign --force --sign "$SIGN_ID" "$bin" >/dev/null 2>&1 || true
  [ "$changed" = 1 ] && echo "  bundled: $(basename "$bin")"
  return 0
}
rewrite_exe "$MAIN" "../Frameworks/"
rewrite_exe "$BS" "../../../../Frameworks/"

# 3. Bundled dylibs: id -> @rpath/<name>, absolute deps -> @loader_path/<name>.
for d in "$FW"/*.dylib; do
  [ -f "$d" ] || continue
  [ -L "$d" ] && continue
  base="$(basename "$d")"
  changed=0
  id="$(otool -D "$d" | tail -1)"
  case "$id" in @rpath/*) ;; *) install_name_tool -id "@rpath/$base" "$d" 2>/dev/null && changed=1 ;; esac
  while read -r dep; do
    is_sys "$dep" && continue
    case "$dep" in @*) continue ;; esac
    install_name_tool -change "$dep" "@loader_path/$(basename "$dep")" "$d" 2>/dev/null && changed=1
  done < <(otool -L "$d" | awk '/^\t/{print $1}')
  [ "$changed" = 1 ] && codesign --force --sign "$SIGN_ID" "$d" >/dev/null 2>&1 || true
done

# 4. Final check: nothing outside the bundle (no build-machine paths) in load commands.
bad=0
for bin in "$MAIN" "$BS" "$FW"/*.dylib; do
  [ -f "$bin" ] || continue
  if otool -L "$bin" | awk '/^\t/{print $1}' | grep -vE '^(/System/|/usr/lib/|@)' >/dev/null; then
    echo "bundle-dylibs: absolute dependency remains in $(basename "$bin")"; bad=1
  fi
done
for d in "$FW"/*.dylib; do
  [ -f "$d" ] || continue
  while read -r dep; do
    case "$dep" in
      @loader_path/*|@rpath/*)
        base="$(basename "$dep")"
        [ "$base" = "$(basename "$d")" ] && continue
        if [ ! -f "$FW/$base" ]; then echo "bundle-dylibs: $(basename "$d") needs $base (missing in Frameworks)"; bad=1; fi ;;
    esac
  done < <(otool -L "$d" | awk '/^\t/{print $1}')
done
[ "$bad" = 0 ] && echo "  frameworks OK ($(ls "$FW"/*.dylib | wc -l | tr -d ' ') dylibs)"
exit "$bad"
