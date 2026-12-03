#!/usr/bin/env bash
# Streams what Helpy does on a phone plugged in by USB: every log line of the app and of the
# widget extension (HelpyLog's taps, loads and failures, Helpy's own lines through TaskBridge,
# the frameworks inside those two processes), and any system line naming an obsidian:// link,
# so a tile tap that fails or opens nothing shows here without a Mac.
#   HELPY_PHONE_UDID=<udid> bash scripts/phone-log.sh [seconds]   (default: until Ctrl-C)
set -euo pipefail

udid="${HELPY_PHONE_UDID:?set HELPY_PHONE_UDID to the UDID of the phone plugged in by USB}"
stream=(uvx --from pymobiledevice3==10.3.0 pymobiledevice3 syslog live --udid "$udid" --no-debug
  -e ' (Helpy|HelpyWidgets)\{' -ei 'obsidian:')

if [ -n "${1:-}" ]; then
  timeout "$1" "${stream[@]}" || [ $? -eq 124 ]
else
  "${stream[@]}"
fi
