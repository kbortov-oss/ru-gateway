#!/bin/bash
# Сборка и установка: ~/Applications/RuGateway.app + команда rugw в ~/.local/bin.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$(pwd)
APP="$HOME/Applications/RuGateway.app"
BIN_DIR="$HOME/.local/bin"

swift build -c release
BUILT=$(swift build -c release --show-bin-path)/RuGateway

# Если приложение запущено, закрываем, иначе файл не заменится чисто.
pkill -x RuGateway 2>/dev/null && sleep 1 || true

rm -rf "$APP.new"
mkdir -p "$APP.new/Contents/MacOS" "$APP.new/Contents/Resources"
cp "$BUILT" "$APP.new/Contents/MacOS/RuGateway"
cp "$ROOT/Resources/Info.plist" "$APP.new/Contents/Info.plist"
codesign --force --sign - "$APP.new"
rm -rf "$APP"
mv "$APP.new" "$APP"

mkdir -p "$BIN_DIR"
cat > "$BIN_DIR/rugw" <<EOF
#!/bin/bash
exec "$APP/Contents/MacOS/RuGateway" "\$@"
EOF
chmod +x "$BIN_DIR/rugw" "$ROOT/raycast/"*.sh

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
echo "Установлено: $APP"
