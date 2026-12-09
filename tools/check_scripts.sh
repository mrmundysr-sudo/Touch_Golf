#!/bin/bash
# Parse/compile-check every GDScript file (fast, headless). Usage: tools/check_scripts.sh [godot]
G=${1:-godot}
cd "$(dirname "$0")/.."
fail=0
for f in $(git ls-files '*.gd' 2>/dev/null; find scripts tests tools -name '*.gd' -newer project.godot 2>/dev/null) ; do echo $f; done | sort -u > /tmp/tg_check_list.txt
while read -r f; do
  out=$(timeout 60 "$G" --headless --path . --check-only --script "$f" 2>&1 | grep -E "SCRIPT ERROR|Parse Error|Compile Error" | head -3)
  if [ -n "$out" ]; then echo "== $f"; echo "$out"; fail=1; fi
done < /tmp/tg_check_list.txt
if [ $fail = 0 ]; then echo "all scripts OK"; else echo "SCRIPT CHECK FAILED"; fi
exit $fail
