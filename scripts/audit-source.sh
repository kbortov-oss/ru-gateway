#!/bin/bash
# Не пускает в публичный код личные данные: IP-адреса серверов, домашние пути, ключи.
# С --history проверяет и всю историю git.
set -euo pipefail
cd "$(dirname "$0")/.."

IP='\b([0-9]{1,3}\.){3}[0-9]{1,3}\b'
ALLOWED_IP='\b(127\.0\.0\.1|0\.0\.0\.0|10\.0\.0\.5|192\.168\.0\.1)\b'
PATTERNS='(/Users/[a-z]|BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]{20}|sk-[A-Za-z0-9]{20})'

check_text() {
  local where="$1" text="$2" bad
  bad=$(printf '%s\n' "$text" | grep -nE "$IP" | grep -vE "$ALLOWED_IP" || true)
  bad+=$(printf '%s\n' "$text" | grep -nE "$PATTERNS" || true)
  if [[ -n "$bad" ]]; then
    echo "Найдены личные данные в $where:"
    echo "$bad"
    return 1
  fi
}

status=0
check_text "рабочих файлах" "$(git ls-files -z | xargs -0 cat)" || status=1
if [[ "${1:-}" == "--history" ]]; then
  check_text "истории git" "$(git log -p --all)" || status=1
fi
[[ $status -eq 0 ]] && echo "Аудит чистый"
exit $status
