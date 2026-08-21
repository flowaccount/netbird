#!/usr/bin/env bash
# ============================================================================
# build-pkg.sh — wrap the universal darwin binary in a signed, notarized .pkg
#
#   ./build-pkg.sh <path-to-netbird-binary> <version> <output.pkg>
#
# goreleaser produces the universal binary (universal_binaries: id netbird)
# but not a macOS installer package. Upstream builds that outside the repo,
# which is why this exists.
#
# Signing and notarization are REQUIRED, not optional: an unsigned or
# un-notarized package is blocked by Gatekeeper, and would also be refused by
# the fleet's System Extensions and Santa policies.
#
# Environment:
#   MACOS_SIGN_APP_IDENTITY       "Developer ID Application: … (TEAMID)"
#   MACOS_SIGN_INSTALLER_IDENTITY "Developer ID Installer: … (TEAMID)"
#   MACOS_NOTARY_KEYCHAIN_PROFILE notarytool profile name  (optional; skips
#                                 notarization if unset — for local testing
#                                 only, never for a release)
# ============================================================================
set -euo pipefail

BIN="${1:?path to netbird binary}"
VERSION="${2:?version}"
OUT="${3:?output .pkg path}"

: "${MACOS_SIGN_APP_IDENTITY:?Developer ID Application identity required}"
: "${MACOS_SIGN_INSTALLER_IDENTITY:?Developer ID Installer identity required}"

ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT"' EXIT
install -d "$ROOT/payload/usr/local/bin"
install -m 0755 "$BIN" "$ROOT/payload/usr/local/bin/netbird"
install -d "$ROOT/scripts"
install -m 0755 "$(dirname "$0")/postinstall" "$ROOT/scripts/postinstall"

echo "── signing binary"
codesign --force --timestamp --options runtime \
  --sign "$MACOS_SIGN_APP_IDENTITY" \
  "$ROOT/payload/usr/local/bin/netbird"
codesign --verify --strict --verbose=2 "$ROOT/payload/usr/local/bin/netbird"

echo "── building component package"
pkgbuild \
  --root "$ROOT/payload" \
  --scripts "$ROOT/scripts" \
  --identifier io.netbird.client \
  --version "$VERSION" \
  --install-location / \
  "$ROOT/component.pkg"

echo "── signing installer"
productbuild --package "$ROOT/component.pkg" "$ROOT/unsigned.pkg"
productsign --sign "$MACOS_SIGN_INSTALLER_IDENTITY" "$ROOT/unsigned.pkg" "$OUT"
pkgutil --check-signature "$OUT"

if [ -n "${MACOS_NOTARY_KEYCHAIN_PROFILE:-}" ]; then
  echo "── notarizing (this blocks until Apple responds)"
  xcrun notarytool submit "$OUT" \
    --keychain-profile "$MACOS_NOTARY_KEYCHAIN_PROFILE" --wait
  xcrun stapler staple "$OUT"
  xcrun stapler validate "$OUT"
else
  echo "  ⚠️  MACOS_NOTARY_KEYCHAIN_PROFILE unset — NOT notarized."
  echo "     Gatekeeper will block this package. Local testing only."
fi

echo "  ✓ $OUT"
