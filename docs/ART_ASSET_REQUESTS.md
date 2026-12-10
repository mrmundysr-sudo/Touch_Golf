# Visual asset needs

The running list of artwork that would improve the game or make the next character faster. Updated 10 Dec 2026
after the Matthew v2 delivery. Exact sizes, joints, views and naming are in **docs/CHARACTER_STANDARD.md**. The
prompts are in **docs/ART_GENERATION_PROMPTS.md**, and the lessons from Matthew v2 are in
**docs/CHARACTER_ART_PRODUCTION.md**.

## A. Matthew v2: what we missed (short fixes, in priority order)

All 32 delivered images are in the game. These are the gaps that remain after correction. Each is optional, but
each one removes a visible compromise.

| # | Missing / weak | Why it matters | Ask for |
|---|---|---|---|
| A1 | **Expressions drawn as a different face** (focused, happy, cheering, disappointed, surprised) | his face visibly changes between reactions | the 5 expressions as **edits of `front__head.png`**: "keep everything, change only eyes, brows and mouth" |
| A2 | **Turned-head expressions** (3/4 and side) | after impact the head turns side-on, so the front-view reactions cannot show at the finish | `three_quarter__head__happy/disappointed/cheering`, `side__head__happy/disappointed/cheering` (edits of #08 / #09) |
| A3 | **Bare upper arm below the sleeve** | the upper-arm parts are sleeve only, so the sleeve was stretched down to the elbow; the A-pose shows a short sleeve, then bare arm | `front__upper_arm_l/r`: short sleeve **plus bare skin to the elbow** |
| A4 | **Forearms without a cuff, at A-pose width** | the delivered forearms had a long-sleeve cuff (erased) and body-builder width (narrowed) | `front__forearm_l/r`: bare skin from above the elbow to the wrist |
| A5 | **Right hand drawn like the left** (wrist at the top, fingers stacked down a vertical grip) | the sideways hand works, but its wrist meets the forearm at an angle | `front__hand_r` on a vertical **green dowel** |
| A6 | **Trousers pelvis** (no shorts hems) and **turned torsos without armholes** | currently hidden by fades and patches | `front/three_quarter/side__pelvis`, `three_quarter/side__torso` |
| A7 | **Trail shoe on its toe** (heel lifted, seen from the front) | at the finish the trail foot rolls; a front-view shoe is foreshortened instead | `front__foot_r_toe.png` |

## B. Extras for the next character (ask for these from the start)

1. **The A-pose first**, approved before anything else, with no background. Then the parts as edits / cut-outs of it
   (one scale, one palette, one face).
2. **Palette swatches** for the character (shirt, trousers, skin, hair, shoes, glove) to paste into every prompt.
3. **Expression set as edits** of the front head, plus the three key ones (happy, disappointed, cheering) in 3/4
   and side.
4. **Hands on a green dowel**: closed (grip), plus **open** (wave, celebrate), **fist** (boxing / fist pump) and
   **pointing**.
5. **Side-view legs and shoes** (thigh, shin, foot in profile) for walking and side-on games.
6. **Back view** of head, torso and pelvis (adventure and fighting games turn their backs to the camera).

## C. For the wider Touch portfolio (reuse of the same character)

| Game type | Extra parts per character |
|---|---|
| Card / board games (Rummy, Chess, Backgammon, Touch One) | seated pose pieces: thighs seen from the front while seated (foreshortened), hands holding cards, a hand picking up a piece, open palm |
| Boxing / fighting | gloves or fists in front / 3/4 views, guard-position forearms, back view, hit / dazed expressions |
| Adventure | side-view legs, back view, walking shoes in profile, carried props |
| All | the same joints and naming (`<view>__<part>.png`), so one recipe and one import serve every game |

## D. Equipment and environment (still useful)

* Each club drawn **straight, shaft vertical, grip at the top, 1 px = 1 mm** (the Matthew clubs were all drawn
  the same length; real lengths are now set in their JSON instead).
* Ball (a few sizes), tee, flag and pole, cup, tee markers.
* Distant tree / hill "cards" in a few sizes for the horizon.
* UI pieces as individual transparent PNGs (buttons, panels, meter, icons).
* Terrain swatches that **tile seamlessly**.

## E. Motion references (nice to have)

* A clean face-on clip of each motion with the club in a **contrasting colour** (so the club can be tracked
  instead of hand-keyed), the camera locked off, and the arms not hidden behind the body.
* Putting and chipping clips (they currently reuse the full swing, shortened).
* Celebration and disappointment clips (for whole-body reactions).

## Formats (all requests)

PNG, sRGB, **real transparency or plain white**. Never a painted checkerboard. No joint dots, text, frames,
watermarks or ground shadows. File names exactly as listed (`<view>__<part>.png`, `expression__<name>.png`,
`club__<kind>.png`).
