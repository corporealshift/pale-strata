#!/bin/bash
# Publish the Pale Strata dev log page to https://project.skwa.red/pale-strata/
# (the project.skwa.red Apache site, folder /var/www/proj/pale-strata on the droplet).
# Ships index.html and only the files it links to. Dry run by default: pass --go to publish.
set -euo pipefail
cd "$(dirname "$0")/../screenshots"
HOST=${DEPLOY_HOST:-root@blog.skwa.red}
DEST=/var/www/proj/pale-strata/
LIST=$(mktemp)
trap 'rm -f "$LIST"' EXIT
{
    echo index.html
    grep -oE '(src|href)="[^"#?]+' index.html | sed -E 's/^(src|href)="//' | grep -vE '^(https?:|mailto:|/)' | sort -u
} > "$LIST"
while read -r f; do [ -e "$f" ] || echo "warning: linked but missing: $f" >&2; done < "$LIST"
grep -vxFf <(while read -r f; do [ -e "$f" ] || echo "$f"; done < "$LIST") "$LIST" > "$LIST.ok" || true
mv "$LIST.ok" "$LIST"
echo "$(wc -l < "$LIST") files, $(du -ch $(cat "$LIST") | tail -1 | cut -f1)"
if [ "${1:-}" = "--go" ]; then
    ssh "$HOST" "mkdir -p '$DEST'"
    rsync -av --files-from="$LIST" --chmod=D755,F644 . "$HOST:$DEST"
    echo "Published: https://project.skwa.red/pale-strata/"
else
    rsync -an --stats --files-from="$LIST" . "$HOST:$DEST" | grep -E "Number of (regular )?files|Total file size" || true
    echo "Dry run only; pass --go to publish."
fi
