#!/bin/sh
# Builds the website and copies it to ben.terhech.de/classic. Run it from anywhere; `-n` (or any other
# rsync option) is passed on, so `website/2-desktop/deploy.sh -n` shows what would be copied.
set -eu
cd "$(dirname "$0")"

python3 build.py

# The sources build.py reads (pages/, partials/, text/, site.toml, tools/) aren't needed on the server.
rsync --progress \
        --exclude ".DS_Store" \
        --exclude "__pycache__" \
        --exclude "README.md" \
        --exclude "deploy.sh" \
        --exclude "build.py" \
        --exclude "site.toml" \
        --exclude "/pages/" \
        --exclude "/partials/" \
        --exclude "/text/" \
        --exclude "/tools/" \
        -avz "$@" ./ clawmaster:/usr/local/www/web/ben_terhech.de/classic
