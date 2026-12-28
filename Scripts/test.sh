#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p build/tests
xcrun swiftc -whole-module-optimization -Onone -swift-version 5 Sources/Shared/PlaybackPolicy.swift \
  Sources/Shared/WallpaperSettings.swift Sources/Shared/WindowCoverage.swift \
  Sources/Shared/AerialConfiguration.swift Sources/Shared/PlaybackTimeline.swift Tests/main.swift -o build/tests/policy
build/tests/policy
python3 -m unittest discover -s Tests -p 'test_*.py'
xcrun swiftc -j 1 -swift-version 5 Sources/App/LockScreenTransaction.swift Tests/Transaction/main.swift -o build/tests/transaction
build/tests/transaction
xcrun swiftc -j 1 -swift-version 5 Sources/Shared/WallpaperSettings.swift Tests/Settings/main.swift -o build/tests/settings
build/tests/settings
if [[ "${1:-}" == "--menu" ]]; then
  xcrun swiftc -whole-module-optimization -Onone -swift-version 5 Sources/App/StatusMenu.swift Tests/Menu/main.swift \
    -framework AppKit -o build/tests/menu
  build/tests/menu
elif [[ "${1:-}" == "--import" ]]; then
  xcrun swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos15.0" \
    Sources/Shared/WallpaperSettings.swift Sources/App/VideoImporter.swift Tests/Import/main.swift \
    -framework AppKit -framework AVFoundation -o build/tests/import
  build/tests/import "${2:-$HOME/Documents/wallpaper/mylivewallpapers.com-Torii-Gate-Ninomae-Inanis.mp4}"
elif [[ "${1:-}" == "--screen-saver" ]]; then
  xcrun swiftc -O -swift-version 5 Tests/ScreenSaver/main.swift \
    -framework AppKit -framework AVFoundation -framework ScreenSaver -o build/tests/screen-saver
  build/tests/screen-saver "${2:-$PWD/build/Airloom.saver}"
elif [[ "${1:-}" == "--timeline" ]]; then
  xcrun swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos15.0" \
    Sources/Shared/*.swift Sources/App/DesktopController.swift \
    Sources/App/LockScreenTimeline.swift Tests/Timeline/main.swift \
    -framework AppKit -framework AVFoundation -o build/tests/timeline
  build/tests/timeline
elif [[ "${1:-}" == "--memory" ]]; then
  xcrun swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos15.0" \
    Sources/Shared/WallpaperSettings.swift Sources/Shared/PlaybackTimeline.swift Sources/Shared/LoopingVideoView.swift Tests/Memory/main.swift \
    -framework AppKit -framework AVFoundation -o build/tests/memory
  build/tests/memory
fi
xcrun swiftc -swift-version 5 Sources/App/LockScreenBackup.swift Tests/Recovery/main.swift -o build/tests/recovery
build/tests/recovery
