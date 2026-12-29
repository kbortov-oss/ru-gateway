#!/bin/bash

# @raycast.schemaVersion 1
# @raycast.title Всегда через шлюз
# @raycast.mode compact
# @raycast.packageName Шлюз
# @raycast.icon 📌
# @raycast.argument1 { "type": "text", "placeholder": "ссылка" }
# @raycast.description Добавить сайт в список «всегда через шлюз»

exec "$HOME/.local/bin/rugw" add "$1"
