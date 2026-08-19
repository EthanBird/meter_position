#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"

dart format --output=none --set-exit-if-changed .

for package_dir in \
  packages/locator_ids \
  packages/locator_domain \
  packages/locator_contracts \
  packages/locator_validation \
  packages/locator_crypto \
  packages/locator_taskpack \
  packages/locator_platform_interfaces \
  packages/locator_sync
do
  (
    cd "$package_dir"
    dart pub get
    dart analyze --fatal-infos
    dart test
  )
done

for app_dir in apps/locator_pc apps/locator_field
do
  (
    cd "$app_dir"
    flutter pub get
    flutter analyze --fatal-infos
    flutter test
  )
done

dart run tool/validate_schemas.dart
