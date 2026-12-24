#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

files=()
while IFS= read -r file; do
  files+=("$file")
done < <(find . \
  \( -path './.git' -o -path './.build' -o -path './dist' \) -prune -o \
  -type f \( -name '*.swift' -o -name '*.md' -o -name '*.yml' -o -name '*.sh' -o -name '*.json' -o -name '*.txt' \) -print)

fail=0

scan() {
  local label="$1"
  local pattern="$2"
  local hits
  hits="$(grep -nE -I -- "$pattern" "${files[@]}" || true)"
  if [[ -n "$hits" ]]; then
    echo "Privacy scan failed: $label"
    echo "$hits"
    fail=1
  fi
}

# Common live-looking secret prefixes with a payload, not short documentation mentions.
scan "API key prefix" 'sk-[A-Za-z0-9_-]{16,}|sk-ant-[A-Za-z0-9_-]{8,}|ghp_[A-Za-z0-9]{20,}|xox[baprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}'

# Email addresses.
scan "email address" '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'

# RFC1918 private LAN addresses.
scan "private LAN IP" '\b(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[0-1])\.[0-9]{1,3}\.[0-9]{1,3})\b'

if [[ "$fail" -ne 0 ]]; then
  exit 1
fi

echo "Privacy scan passed."
