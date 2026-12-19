#!/usr/bin/env bash
# Prepares a cloud session's machine for the forge's and the apps' checks
# (format, analyze, unit tests): installs the Flutter version CI pins, for
# every user. Runs as root on a fresh Ubuntu, once per environment: a cloud
# environment's setup script is the one line
#   curl -fsSL https://raw.githubusercontent.com/yigit-cuhadar/MobileAppForge/main/tools/cloud_setup.sh | bash
# (workflow/build.md › Cloud sessions). Nothing here builds for a device.
# Usage: tools/cloud_setup.sh
set -euo pipefail

# The workflows' flutter-version; tools/tests/test_flutter_pin.py keeps
# them equal.
FLUTTER_VERSION=3.50.1

missing=""
for tool in curl:curl git:git unzip:unzip xz:xz-utils; do
  command -v "${tool%%:*}" >/dev/null || missing="$missing ${tool##*:}"
done
if [ -n "$missing" ]; then
  apt-get update -qq
  # shellcheck disable=SC2086
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    ca-certificates $missing
fi

rm -rf /opt/flutter
curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
  | tar -xJ -C /opt
# The archive's files belong to another user, and the session's user must
# be able to write the SDK's cache.
git config --system --add safe.directory /opt/flutter
chmod -R a+rwX /opt/flutter
ln -sf /opt/flutter/bin/flutter /opt/flutter/bin/dart /usr/local/bin/
flutter --disable-analytics
flutter --version
