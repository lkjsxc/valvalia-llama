#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
pin=$(cat valvalia.rev)
mkdir -p target
if [ ! -d target/valvalia/.git ]; then
    git clone --filter=blob:none --no-checkout https://github.com/lkjsxc/valvalia.git target/valvalia
fi
cd target/valvalia
if ! git cat-file -e "$pin^{commit}" 2>/dev/null; then
    git fetch origin "$pin"
fi
git checkout --detach "$pin"
git diff --quiet HEAD -- || { echo "Local compiler edits in $PWD" >&2; exit 1; }
sh tools/bootstrap.sh
