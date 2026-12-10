#!/bin/bash
# Build HUD Launcher.app.
#
#   ./package.sh          "build/HUD Launcher.app" + build/HUDLauncher.dmg (the app and a link to /Applications to
#                         drag it onto; the file name has no space, so its download URL stays as it is)
#
# The app is signed with the hardened runtime (no code injection into a process that holds the Accessibility
# permission; no entitlements are needed) and with the code-signing identity named by CL_SIGN_IDENTITY when this
# Mac has it: the Accessibility grant follows the certificate and survives new builds.
# Without it the app is ad-hoc signed; then the build also resets its Accessibility entry, because an
# ad-hoc grant is pinned to the old build and only looks enabled.
#
# With a "Developer ID Application" identity the app and the DMG are signed with a secure timestamp, and when
# CL_NOTARY_PROFILE names a notarytool keychain profile the DMG is notarized by Apple and the ticket stapled to it,
# so Gatekeeper opens a downloaded copy without a warning. Any other identity (a self-made one, ad-hoc) cannot be
# notarized: the build says so and goes on.
#
# Environment:
#   VERSION=x.y.z     CFBundleShortVersionString (default 1.0)
#   CL_SIGN_IDENTITY  name of the code-signing identity to use (default: none, ad-hoc)
#   CL_NOTARY_PROFILE notarytool keychain profile (xcrun notarytool store-credentials) for a Developer ID build
#   CL_APP_NAME, CL_EXECUTABLE, CL_BUNDLE_ID, CL_BUILD_DIR
#                     override the bundle name, executable, bundle id and output dir (another flavour of the app)
#   CL_DMG=no         stop after signing: no DMG and no Accessibility reset
#   CL_SWIFT_FLAGS    extra swiftc flags (e.g. -D CL_DEV for a development build)
#
# The binary is universal (arm64 + x86_64) and runs on macOS 14 Sonoma or later, like `make build`.
set -e

if [ $# -gt 0 ]; then
    echo "usage: $0 (no arguments; see the environment variables at the top)" >&2
    exit 2
fi

SIGN_IDENTITY="${CL_SIGN_IDENTITY:-}"
NOTARY_PROFILE="${CL_NOTARY_PROFILE:-}"
VERSION="${VERSION:-1.0}"
APP_NAME="${CL_APP_NAME:-HUD Launcher}"
EXECUTABLE="${CL_EXECUTABLE:-HUDLauncher}"
BUNDLE_ID="${CL_BUNDLE_ID:-com.masiolabs.hudlauncher}"
BUILD_DIR="${CL_BUILD_DIR:-build}"
DMG="${CL_DMG:-yes}"
SWIFT_FLAGS="${CL_SWIFT_FLAGS:-}"
MACOS_MIN="14.0"
ARCHS="arm64 x86_64"

APP_DIR="$BUILD_DIR/$APP_NAME.app"
DMG_FILE="$BUILD_DIR/$EXECUTABLE.dmg"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "🚀 Building $APP_NAME.app ($BUNDLE_ID, $VERSION)..."

# 1. Create structure - from scratch: files left by an older build (e.g. removed resources) would ship otherwise
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# 2. Compile one slice per architecture, then join them into one universal binary
SLICES_DIR="$BUILD_DIR/slices"
mkdir -p "$SLICES_DIR"
SLICES=()
for arch in $ARCHS; do
    swiftc $(find Sources -name "*.swift") -target "$arch-apple-macos$MACOS_MIN" -o "$SLICES_DIR/$EXECUTABLE-$arch" \
        -O $SWIFT_FLAGS
    SLICES+=("$SLICES_DIR/$EXECUTABLE-$arch")
done
lipo -create "${SLICES[@]}" -output "$MACOS_DIR/$EXECUTABLE"

# 3. Create Info.plist
cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$EXECUTABLE</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>$MACOS_MIN</string>
    <key>LSUIElement</key>
    <true/>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
</dict>
</plist>
EOF

# 4. Create AppIcon
if [ -f "Resources/app-icon.png" ]; then
    mkdir -p "$RESOURCES_DIR/AppIcon.iconset"
    sips -z 16 16   Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_16x16.png"
    sips -z 32 32   Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_16x16@2x.png"
    sips -z 32 32   Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_32x32.png"
    sips -z 64 64   Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_32x32@2x.png"
    sips -z 128 128 Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_128x128.png"
    sips -z 256 256 Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_128x128@2x.png"
    sips -z 256 256 Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_256x256.png"
    sips -z 512 512 Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_256x256@2x.png"
    sips -z 512 512 Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_512x512.png"
    sips -z 1024 1024 Resources/app-icon.png --setProperty format png --out "$RESOURCES_DIR/AppIcon.iconset/icon_512x512@2x.png"
    iconutil -c icns "$RESOURCES_DIR/AppIcon.iconset" -o "$RESOURCES_DIR/AppIcon.icns"
    rm -rf "$RESOURCES_DIR/AppIcon.iconset"
fi

# Copy all PNG resources and the Help text (shown in Settings > Help) into the bundle
cp Resources/*.png Resources/help.md "$RESOURCES_DIR/"

IDENTITY_LINE=""
if [ -n "$SIGN_IDENTITY" ]; then
    IDENTITY_LINE="$(security find-identity -v -p codesigning | grep -F "\"$SIGN_IDENTITY\"" | head -n 1 || true)"
fi
DEVELOPER_ID=0
case "$IDENTITY_LINE" in *'"Developer ID Application: '*) DEVELOPER_ID=1 ;; esac

if [ -n "$IDENTITY_LINE" ]; then
    if [ "$DEVELOPER_ID" = 1 ]; then
        # Notarization needs a secure timestamp from Apple on every signature.
        codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_DIR"
    else
        codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP_DIR"
    fi
    SIGNED_STABLE=1
    echo "🔏 Signed with '$SIGN_IDENTITY' (Accessibility grant survives new builds)"
else
    codesign --force --options runtime --sign - "$APP_DIR"
    SIGNED_STABLE=0
    echo "⚠️  No signing identity (CL_SIGN_IDENTITY): ad-hoc signed, Accessibility must be granted again after each build"
fi

if ! codesign -dv "$APP_DIR" 2>&1 | grep -q "flags=.*(runtime)"; then
    echo "❌ $APP_DIR is not signed with the hardened runtime" >&2
    exit 1
fi

if [ "$DMG" = "no" ]; then
    echo "✅ Done! $APP_DIR"
    exit 0
fi

echo "📦 Creating DMG..."
DMG_STAGE="$BUILD_DIR/dmg-stage"
rm -rf "$DMG_STAGE"
mkdir -p "$DMG_STAGE"
cp -R "$APP_DIR" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_FILE"
rm -rf "$DMG_STAGE"

if [ "$SIGNED_STABLE" = 0 ]; then
    echo "🛡️ Ad-hoc build: resetting the stale Accessibility entry for $BUNDLE_ID..."
    tccutil reset Accessibility "$BUNDLE_ID" || true
fi

# Notarization: only Apple's Developer ID can be notarized.
if [ "$DEVELOPER_ID" = 1 ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_FILE"
    if [ -n "$NOTARY_PROFILE" ]; then
        echo "📨 Notarizing $DMG_FILE (notarytool, profile '$NOTARY_PROFILE'; takes minutes)..."
        NOTARY_LOG="$BUILD_DIR/notarytool.log"
        xcrun notarytool submit "$DMG_FILE" --keychain-profile "$NOTARY_PROFILE" --wait \
            | tee "$NOTARY_LOG"
        if ! grep -q "status: Accepted" "$NOTARY_LOG"; then
            echo "❌ Notarization was not accepted (see $NOTARY_LOG; the reasons: xcrun notarytool log <id>" \
                "--keychain-profile '$NOTARY_PROFILE')" >&2
            exit 1
        fi
        xcrun stapler staple "$DMG_FILE"
        xcrun stapler validate "$DMG_FILE"
        spctl --assess --type open --context context:primary-signature -v "$DMG_FILE"
        echo "✅ Notarized and stapled"
    else
        echo "⚠️  Not notarized: set CL_NOTARY_PROFILE to a notarytool keychain profile to notarize this Developer ID build"
    fi
else
    echo "ℹ️  Not notarized: only a 'Developer ID Application' identity can be notarized (this build: ${SIGN_IDENTITY:-ad-hoc})"
fi

echo "✅ Done! DMG created at $DMG_FILE"
