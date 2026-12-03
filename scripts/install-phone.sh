#!/usr/bin/env bash
# Puts a green CI build of Helpy on a phone plugged in by USB, without iloader's
# window: downloads the commit's IPA from build.yml and the phone-install tool
# from phone-install.yml, then signs and installs with the Apple ID iloader keeps.
#   HELPY_PHONE_UDID=<udid> bash scripts/install-phone.sh [commit]   (default: origin/main)
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

udid="${HELPY_PHONE_UDID:?set HELPY_PHONE_UDID to the UDID of the phone plugged in by USB}"
git fetch -q origin
commit=$(git rev-parse --verify "${1:-origin/main}^{commit}")
cache="${XDG_CACHE_HOME:-$HOME/.cache}/helpy-phone-install"

green_run() { # <workflow> <jq filter on headSha and headBranch>
  gh run list --workflow "$1" --status success --limit 100 --json databaseId,headSha,headBranch \
    --jq "[.[] | select($2)][0] | \"\(.databaseId) \(.headSha)\""
}

read -r ipa_run _ <<<"$(green_run build.yml ".headSha == \"$commit\"")"
[ "$ipa_run" != "null" ] || { echo "no green build.yml run for $commit" >&2; exit 1; }
read -r tool_run tool_sha <<<"$(green_run phone-install.yml '.headBranch == "main"')"
[ "$tool_run" != "null" ] || { echo "no green phone-install.yml run on main" >&2; exit 1; }

tool="$cache/tool-$tool_sha/phone-install"
if [ ! -x "$tool" ]; then
  rm -rf "$cache/tool-$tool_sha"
  gh run download "$tool_run" -n phone-install-linux -D "$cache/tool-$tool_sha"
  chmod +x "$tool"
fi

rm -rf "$cache/ipa-$commit"
gh run download "$ipa_run" -n Helpy-ipa -D "$cache/ipa-$commit"

echo "installing ${commit:0:7} (build.yml run $ipa_run) on $udid" >&2
"$tool" "$cache/ipa-$commit/Helpy.ipa" "$udid"
