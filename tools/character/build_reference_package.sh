#!/bin/bash
# Build the Touch Character Studio reference package (ZIP) from the repository:
#   tools/character/build_reference_package.sh <python> <out_dir> [captures_dir]
# <python> needs numpy, pillow, scipy. captures_dir (optional) adds in-game captures / demo videos.
set -e
PY="$1"; OUT="$2"; CAP="${3:-}"
cd "$(dirname "$0")/../.."
NAME=touch_character_reference_v2
STAGE="$OUT/$NAME"
rm -rf "$STAGE" "$OUT/$NAME.zip"
mkdir -p "$STAGE"/{docs,templates,tools,runtime,motion,fixture,provisional,validation,captures}

"$PY" tools/character/make_templates.py templates "$STAGE/templates" >/dev/null
"$PY" tools/character/make_templates.py guide "$STAGE/assembly_guide.png" >/dev/null
"$PY" tools/character/make_templates.py fixture "$STAGE/fixture/test_v2" >/dev/null
"$PY" tools/character/make_templates.py guide "$STAGE/fixture/test_v2_reference_sheet.png" "$STAGE/fixture/test_v2" >/dev/null
find "$STAGE/fixture" -name "*.import" -delete

cp docs/CHARACTER_STANDARD.md docs/ART_GENERATION_PROMPTS.md docs/CHARACTER_SYSTEM.md docs/ART_ASSET_REQUESTS.md docs/CHARACTER_ART_PRODUCTION.md "$STAGE/docs/"
cp tools/character/{standard.py,make_templates.py,import_parts.py,validate_character.py,prep_art.py,build_reference_package.sh} "$STAGE/tools/"
mkdir -p "$STAGE/tools/recipes" && cp tools/character/recipes/*.json "$STAGE/tools/recipes/"
cp scripts/character/rig2d/*.gd scripts/character/rig_golfer.gd "$STAGE/runtime/"
cp assets/motion/full_swing.json "$STAGE/motion/"
cp tests/test_rig2d.gd tools/rig_preview.gd tools/rig_game_capture.gd "$STAGE/validation/"

# the reference character (v2) exactly as the game ships it, plus the earlier v1 Matthew (compatibility example)
mkdir -p "$STAGE/character" "$STAGE/provisional"
cp -r assets/characters2d/matthew "$STAGE/character/matthew"
mkdir -p "$STAGE/character/shared" && cp -r assets/characters2d/shared/clubs "$STAGE/character/shared/"
cp -r assets/characters2d/matthew_v1 "$STAGE/provisional/matthew_v1"
cp assets/characters2d/shared/club_iron.* "$STAGE/provisional/" 2>/dev/null || true
"$PY" tools/character/make_templates.py guide "$STAGE/character/matthew_reference_sheet.png" assets/characters2d/matthew >/dev/null
find "$STAGE/character" "$STAGE/provisional" -name "*.import" -delete

{
  for p in assets/characters2d/matthew tests/fixtures/characters2d/test_v2 assets/characters2d/matthew_v1 assets/characters2d/riley; do
    "$PY" tools/character/validate_character.py "$p" || true
    echo
  done
} > "$STAGE/validation/validator_report.txt" 2>&1

if [ -n "$CAP" ] && [ -d "$CAP" ]; then
  cp -r "$CAP"/. "$STAGE/captures/"
fi

cat > "$STAGE/README.md" <<EOF
# Touch Character Studio - reference package (character standard v2)

Built $(date -u +%Y-%m-%d) from Touch_Golf commit $(git rev-parse --short HEAD).

| Folder | What |
|---|---|
| docs/CHARACTER_STANDARD.md | the standard: reference figure, joints, the 15 parts with canvas / pivot / tip / z, views, expressions, clubs, manifest schema, validation requirements |
| docs/ART_GENERATION_PROMPTS.md | numbered prompts (0-32) for ChatGPT / Grok to draw the high-quality Matthew parts |
| templates/ | one guide image per part and view: exact canvas, pivot (red), tip (blue), overlap area, facing |
| assembly_guide.png | illustrated assembly: how the parts fit on the skeleton, with every joint |
| fixture/test_v2 | flat-shape TEST character that exercises the v2 runtime (views, expressions, hands, feet) - not art |
| character/matthew | **the reference character**: Matthew v2 as shipped (15 parts, 3/4 + side views, 6 expressions) + its reference sheet; shared clubs |
| provisional/matthew_v1 | the earlier v1 Matthew (front only) - a compatibility example |
| tools/ | standard.py (the numbers), prep_art.py + recipes/ (raw art corrections), import_parts.py (artwork -> package), validate_character.py, make_templates.py |
| runtime/ | the Godot 4 rig: TGCharacter2D, TGPoseSolver2D, TGMotion2D, TGRigGolfer |
| motion/ | the shared full-swing motion (touch-motion2d/1 with yaw channels) |
| validation/ | tests and capture tools, validator report |
| captures/ | in-game key poses (landscape and portrait), key-pose sheets, demo swing recordings |

**Status:** Matthew v2 is the completed reference character: ChatGPT artwork corrected by the recipe, validated,
and playing the shared swing in the game. docs/CHARACTER_ART_PRODUCTION.md records what to do differently next time;
docs/ART_ASSET_REQUESTS.md lists the remaining art gaps.
EOF

(cd "$OUT" && zip -qr "$NAME.zip" "$NAME")
echo "$OUT/$NAME.zip"
