#!/bin/bash
# Тесты ядра. С Xcode — обычный swift test. Только с Command Line Tools фреймворк
# Swift Testing лежит отдельно, путь к нему передаём явно.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(xcode-select -p)" == *CommandLineTools* ]]; then
  F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
  swift test -Xswiftc -F"$F" -Xlinker -F"$F" -Xlinker -rpath -Xlinker "$F" "$@"
else
  swift test "$@"
fi
