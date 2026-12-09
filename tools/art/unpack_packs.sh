#!/bin/bash
# Reassemble the owner's chunked art packs (.touch-uploads + *.touchmanifest) and extract them side by side into
# art_source/ (git-ignored, ignored by Godot). Verifies each pack's SHA-256 against its manifest.
set -e
cd "$(dirname "$0")/../.."
mkdir -p art_source/_packs
touch art_source/.gdignore
for m in *.touchmanifest; do
  path=$(grep '^path=' "$m" | cut -d= -f2); sha=$(grep '^sha256=' "$m" | cut -d= -f2)
  cat $(ls -d .touch-uploads/$sha/* | sort) > "art_source/_packs/$path"
  echo "$sha  art_source/_packs/$path" | sha256sum -c -
  unzip -q -o "art_source/_packs/$path" -d art_source
done
