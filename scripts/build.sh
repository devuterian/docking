#!/usr/bin/env bash
# Docking.app을 빌드해서 build/Docking.app에 둔다. --install이면 /Applications에도 넣는다.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -project Docking.xcodeproj -scheme Docking -configuration Release \
  -derivedDataPath build/DerivedData CODE_SIGN_IDENTITY=- build -quiet
rm -rf build/Docking.app
cp -R build/DerivedData/Build/Products/Release/Docking.app build/Docking.app
# DOCKING_SIGN_IDENTITY에 고정 서명 인증서(이름이나 SHA-1)를 주면 그걸로 서명한다.
# 임시 서명(-)이면 빌드할 때마다 macOS가 다른 앱으로 보고 이동식 볼륨 접근 권한을 다시 묻는다.
if [[ -n "${DOCKING_SIGN_IDENTITY:-}" ]]; then
  codesign --force --deep --sign "$DOCKING_SIGN_IDENTITY" build/Docking.app
else
  echo "warning: 서명 인증서가 없어 임시 서명함. 권한을 다시 물을 수 있음." >&2
  codesign --force --deep --sign - build/Docking.app
fi
if [[ "${1:-}" == "--install" ]]; then
  pkill -x Docking 2>/dev/null || true
  if [[ -d /Applications/Docking.app ]]; then
    mv /Applications/Docking.app ~/.Trash/"Docking-$(date +%Y%m%d-%H%M%S).app"
  fi
  cp -R build/Docking.app /Applications/Docking.app
  echo "installed /Applications/Docking.app"
fi
