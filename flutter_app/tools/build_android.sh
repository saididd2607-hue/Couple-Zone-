#!/usr/bin/env bash
# Builds debug APK, signed release APK and AAB into ./dist
# Requires Flutter SDK + Android SDK, and env.json (copy env.example.json).
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f env.json ] || { echo "Create env.json from env.example.json first"; exit 1; }
[ -f android/key.properties ] || echo "WARNING: android/key.properties missing: release will be debug-signed"
python3 tools/check_strings.py
flutter pub get
flutter analyze
flutter test
mkdir -p dist
flutter build apk --debug --dart-define-from-file=env.json
cp build/app/outputs/flutter-apk/app-debug.apk dist/couple-zone-debug.apk
flutter build apk --release --dart-define-from-file=env.json
cp build/app/outputs/flutter-apk/app-release.apk dist/couple-zone-release.apk
flutter build appbundle --release --dart-define-from-file=env.json
cp build/app/outputs/bundle/release/app-release.aab dist/couple-zone-release.aab
ls -lh dist
