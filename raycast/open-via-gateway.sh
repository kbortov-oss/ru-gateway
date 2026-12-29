#!/bin/bash

# @raycast.schemaVersion 1
# @raycast.title Через шлюз
# @raycast.mode compact
# @raycast.packageName Шлюз
# @raycast.icon 🌍
# @raycast.argument1 { "type": "text", "placeholder": "ссылка" }
# @raycast.description Открыть сайт через шлюз

exec "$HOME/.local/bin/rugw" open "$1"
