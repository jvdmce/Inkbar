#!/bin/bash
# Check the finished executable and its signed entitlements.
set -euo pipefail
app="${1:-.build/Xcode/Build/Products/Release/Inkbar.app}"
expected_id="${2:-io.github.jvdmce.inkbar}"
bin="$app/Contents/MacOS/Inkbar"
info="$app/Contents/Info.plist"
resources="$app/Contents/Resources"
manifest="$resources/PrivacyInfo.xcprivacy"
root="$(cd "$(dirname "$0")/.." && pwd)"

fail() { printf '%s\n' "$1" >&2; exit 1; }

/usr/bin/codesign --verify --strict --all-architectures --verbose=2 "$app"
if LC_ALL=C /usr/bin/grep -aqE '/Users/[^/]+/|/private/var/folders/' "$bin"; then
    echo "Found a local build path embedded in the executable." >&2
    exit 1
fi
case "$(/usr/bin/lipo -archs "$bin")" in
    'arm64 x86_64'|'x86_64 arm64') ;;
    *) echo "Expected a universal Apple silicon and Intel binary" >&2; exit 1 ;;
esac
for arch in arm64 x86_64; do
    entitlements="$(/usr/bin/codesign -d --arch "$arch" --entitlements - --xml "$app" 2>/dev/null |
        /usr/bin/plutil -convert json -o - -- -)"
    if [[ "$entitlements" != '{"com.apple.security.app-sandbox":true}' ]]; then
        echo "Unexpected release entitlement on $arch" >&2
        exit 1
    fi
    flags="$(/usr/bin/codesign -d --arch "$arch" --verbose=2 "$app" 2>&1)"
    [[ "$flags" == *'runtime)'* || "$flags" == *'runtime,'* ]] || { echo "Hardened runtime missing on $arch" >&2; exit 1; }
    printf '%s\n' "$arch verified with the hardened runtime and only App Sandbox enabled"
done
[[ "$(/usr/bin/plutil -extract LSUIElement raw -o - "$info")" == true ]]
[[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$info")" == "$expected_id" ]]
[[ "$(/usr/bin/plutil -extract LSMinimumSystemVersion raw -o - "$info")" == 26.0 ]]
for file in Inkbar.icns Dusk@2x.png PrivacyInfo.xcprivacy LICENSE PRIVACY.md; do
    test -s "$resources/$file"
done
/usr/bin/cmp "$resources/LICENSE" "$root/LICENSE"
/usr/bin/cmp "$resources/PRIVACY.md" "$root/PRIVACY.md"
/usr/bin/plutil -lint "$info" "$manifest"
if /usr/bin/plutil -p "$info" | /usr/bin/grep -Eq 'UsageDescription|NSAppTransportSecurity|CFBundleURLTypes|NSAppleScriptEnabled'; then
    fail "Unexpected permission, transport exception, URL handler or scripting entry."
fi
[[ "$(/usr/bin/plutil -extract NSPrivacyTracking raw -o - "$manifest")" == false ]]
for array in NSPrivacyTrackingDomains NSPrivacyCollectedDataTypes; do
    [[ "$(/usr/bin/plutil -extract "$array" json -o - "$manifest")" == '[]' ]]
done
[[ "$(/usr/bin/plutil -extract NSPrivacyAccessedAPITypes.0.NSPrivacyAccessedAPIType raw -o - "$manifest")" == NSPrivacyAccessedAPICategoryUserDefaults ]]
[[ "$(/usr/bin/plutil -extract NSPrivacyAccessedAPITypes.0.NSPrivacyAccessedAPITypeReasons json -o - "$manifest")" == '["CA92.1"]' ]]
if /usr/bin/plutil -extract NSPrivacyAccessedAPITypes.1 json -o - "$manifest" >/dev/null 2>&1; then
    fail "Unexpected additional required-reason API."
fi
[[ -z "$(/usr/bin/find "$app" -type l -print)" ]] || fail "Unexpected symlink in the app."
[[ "$(/usr/bin/find "$app" -type f \( -perm -100 -o -perm -010 -o -perm -001 \) -print)" == "$bin" ]] || fail "Expected a single executable."
# Regression guard for sensitive APIs. These checks complement the signed sandbox and code review.
symbols="$(/usr/bin/nm -arch all -u "$bin")"
if /usr/bin/grep -Eq 'CGWindowList|CGEventTap|CG(Request|Preflight)ScreenCapture|CGDisplayCreateImage|AXUIElement|AXIsProcessTrusted|NSPasteboard|NSURLSession|NSAppleScript|NSWorkspaceDidActivateApplication|SCScreenshotManager|SCStream|_socket$|_connect$|_posix_spawn' <<< "$symbols"; then
    fail "Review the unexpected sensitive or networking API import."
fi
if LC_ALL=C /usr/bin/grep -aqE 'addGlobalMonitorForEvents|setDesktopImageURL|desktopImageURLForScreen|ScreenCaptureKit' "$bin"; then
    fail "Unexpected input monitoring, wallpaper or screen recording entry point."
fi
if ! /usr/bin/otool -arch all -L "$bin" | /usr/bin/awk '
    /^\t/ {
        count++
        if ($1 !~ /^\/(System\/Library|usr\/lib)\//) bad = 1
    }
    END { exit (count == 0 || bad) }
'; then
    echo "Could not verify an exclusively system library dependency list." >&2
    exit 1
fi
echo "Inkbar release checks passed."
