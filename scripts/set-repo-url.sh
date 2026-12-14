#!/usr/bin/env bash
# Replace the repo URL placeholder in the Argo CD manifests.
# Usage: scripts/set-repo-url.sh https://github.com/OWNER/aws-platform.git
set -euo pipefail

url="${1:-}"
[[ -n "$url" ]] || { echo "Usage: $0 <git repo url>" >&2; exit 1; }

cd "$(dirname "$0")/.."
grep -rl 'REPLACE_WITH_REPO_URL' gitops | while read -r file; do
  sed -i "s|REPLACE_WITH_REPO_URL|${url}|g" "$file"
  echo "updated $file"
done
