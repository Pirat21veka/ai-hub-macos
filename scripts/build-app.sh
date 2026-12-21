#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="AI Hub"
EXECUTABLE="AIHub"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"
MAKE_ARCHIVE=1
if [[ "${1:-}" == "--no-archive" ]]; then
    MAKE_ARCHIVE=0
fi
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/aihub-build.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
STAGED_APP="$STAGING/$APP_NAME.app"

echo "==> Сборка release…"
if swift build -c release --arch arm64 --arch x86_64 >/tmp/aihub-universal-build.log 2>&1; then
    BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
    echo "    Универсальный бинарник: arm64 + x86_64"
else
    echo "    Универсальная сборка недоступна, собираю архитектуру этого Mac…"
    swift build -c release
    BIN_DIR="$(swift build -c release --show-bin-path)"
fi

if [[ ! -x "$BIN_DIR/$EXECUTABLE" ]]; then
    echo "Не найден бинарник: $BIN_DIR/$EXECUTABLE" >&2
    exit 1
fi

case "$APP" in
    "$ROOT"/dist/*.app) ;;
    *)
        echo "Неожиданный путь приложения: $APP" >&2
        exit 1
        ;;
esac

echo "==> Сборка бандла во временной папке вне iCloud…"
mkdir -p "$STAGED_APP/Contents/MacOS" "$STAGED_APP/Contents/Resources"
cp "$BIN_DIR/$EXECUTABLE" "$STAGED_APP/Contents/MacOS/$EXECUTABLE"
cp "$ROOT/Resources/Info.plist" "$STAGED_APP/Contents/Info.plist"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$STAGED_APP/Contents/Resources/AppIcon.icns"
fi
if [[ -f "$ROOT/Resources/AppIcon.png" ]]; then
    cp "$ROOT/Resources/AppIcon.png" "$STAGED_APP/Contents/Resources/AppIcon.png"
fi
printf 'APPL????' > "$STAGED_APP/Contents/PkgInfo"

echo "==> Подпись (ad-hoc)…"
codesign --force --deep --sign - "$STAGED_APP"

echo "==> Проверка подписи…"
codesign --verify --deep --strict "$STAGED_APP"

echo "==> Публикация в dist…"
mkdir -p "$DIST"
rm -rf "$APP"
ditto "$STAGED_APP" "$APP"

if [[ "$MAKE_ARCHIVE" == "1" ]]; then
    ZIP="$DIST/$APP_NAME.zip"
    echo "==> Архив для переноса…"
    rm -f "$ZIP"
    ditto -c -k --norsrc --keepParent "$STAGED_APP" "$ZIP"
fi

echo
echo "Готово: $APP"
if [[ "$MAKE_ARCHIVE" == "1" ]]; then
    echo "Архив: $ZIP"
fi
echo "Запуск: open \"$APP\""
if [[ "$MAKE_ARCHIVE" == "1" ]]; then
    echo "Надёжный запуск вне iCloud: распакуйте архив в /Applications или ~/Applications."
fi
