# Matthew reference character - artwork request and image-generation prompts

> **Delivered and integrated (10 Dec 2026).** For the next character, use the improved method and wording in
> **docs/CHARACTER_ART_PRODUCTION.md** (section 3: A-pose first, parts as edits of it, expressions as edits of the
> front head, hands on a green dowel, palette hex codes). The remaining Matthew gaps are listed in
> docs/ART_ASSET_REQUESTS.md (section A).

**Why this exists.** The request was one complete, high-quality Matthew parts package. The game side of that is done
(rig v2: views, expressions, separate hands and feet, validator, importer, tests). The illustrations themselves are
not: I cannot draw new graphite artwork at the required quality, and cutting more parts out of the existing sheets
would be the inferior placeholder art the brief rules out. These prompts are for ChatGPT or Grok. Every image they
produce drops straight into `tools/character/import_parts.py`.

**Artwork pack ZIP** (`touch_golf_matthew_artwork_pack.zip`, built by `tools/character/build_chatgpt_pack.py`,
published as a GitHub release asset): these docs, the original Matthew references (R1-R3), the assembly guide, the 33
templates numbered 00-32 in production order (`3_templates_in_order/NN_...`), and the exact spec
(`SPEC_dimensions_pivots_naming.md/.csv/.json`). Start with its `00_START_HERE.md`.

## How to run it (ChatGPT / Grok)

1. **One conversation for the whole set**, so the style and the character stay consistent. Start by attaching the
   three references below and sending prompt **0** (the style and character lock). Then send prompts 1-32 one at a
   time in the same conversation.
2. With every part prompt, **attach that part's template** (`docs/character_standard/templates/<view>__<part>.png`,
   in the ZIP). It shows the exact shape area, the joints (red = pivot, blue = tip) and the facing. Say "match this
   template's framing; do not copy the grid, dots or labels".
3. Ask for **portrait 1024x1536** (or the largest the tool gives), **plain white background**, the part **filling the
   frame top to bottom** like the template. Larger is fine; smaller than the template's canvas is rejected (no
   upscaling).
4. Name each result exactly as in the table (e.g. `front__torso.png`) and put them all in one folder. Then:
   `python3 tools/character/import_parts.py <folder> assets/characters2d/matthew_v2 --id matthew --name Matthew`
   and `python3 tools/character/validate_character.py assets/characters2d/matthew_v2`.
5. Reject and regenerate any image that adds text, a frame, joint dots, a shadow on the ground, a second figure,
   colour beyond muted sepia, or a different shirt or haircut from the previous parts.

### Reference images to attach

| | File (owner's art pack, `art_source/`) | Use |
|---|---|---|
| R1 | `characters/matthew_turnaround_rig_reference.png` | identity, clothing, proportions, the 8-angle turnaround (the "Right" and "3/4 Right" panels are the side and three-quarter views we need) |
| R2 | `reference/matthew_touch_chess_original.jpg` | face likeness |
| R3 | `characters/full_swing_sequence.png` | style of the golf drawings, the gloved left hand |
| T* | `docs/character_standard/templates/*.png` and `assembly_guide.png` | framing, joints, overlap margins |

## Prompt 0 - style and character lock (send first, with R1-R3)

> You are illustrating parts of one character for a 2D skeletal animation rig in a mobile golf game. Match the
> attached turnaround exactly: Matthew - stocky build, curly medium-length hair, clean-shaven, a collared button-up
> work shirt with sleeves rolled to just below the elbow, dark leather belt with a plain buckle, heavy cotton work
> trousers, brown leather golf shoes. For golf he wears a white glove on his LEFT hand only.
> Style: hand-drawn graphite pencil and ink on warm paper, fine crosshatching for shading, a muted sepia palette
> (warm greys and browns only), confident outer line of even weight, light from the upper left.
> Every image I ask for shows **one isolated body part** (or one head), centred, filling the frame top to bottom, on a
> plain flat white background, with no text, no labels, no frame, no joint markers, no cast shadow, no other objects.
> Keep the line weight, hatching density, lighting and colours identical across all images. Reply "ready".

## Prompts 1-32 (numbered asset requirements)

Each prompt below is sent as: **"Using the attached template for framing: draw <description>. <part notes>."**
"Template" = the file named in the table. Canvas = the template size; generate larger (at least 2x) in the same
aspect ratio.

| # | File name to save as | Template / canvas | Draw |
|---|---|---|---|
| 1 | `front__torso.png` | front__torso 460x720 | Matthew's torso from the front, collar to just below the belt line, **with no arms at all**: the shirt's shoulder seams end in smooth rounded shoulder caps where the arms would attach; the open collar shows the base of the neck; shirt tail tucked in. |
| 2 | `three_quarter__torso.png` | three_quarter__torso 460x720 | The same armless torso turned 45 degrees to face screen right (as in the turnaround's "3/4 Right" panel). |
| 3 | `side__torso.png` | side__torso 460x720 | The same armless torso in profile facing screen right ("Right" panel): chest, back, rounded shoulder cap. |
| 4 | `front__pelvis.png` | front__pelvis 360x260 | Belt and trousers from the waist to the top of the thighs, front view: belt with buckle, fly, the crotch seam; cut off cleanly where the legs begin, rounded at the bottom corners. |
| 5 | `three_quarter__pelvis.png` | three_quarter__pelvis | The same, turned 45 degrees to face screen right. |
| 6 | `side__pelvis.png` | side__pelvis | The same, in profile facing screen right. |
| 7 | `front__head.png` | front__head 340x400 | Matthew's head and neck from the front, neutral relaxed expression, the neck ending at the collar line (no shirt). Use R2 for the likeness. |
| 8 | `three_quarter__head.png` | three_quarter__head | The same head turned 45 degrees to face screen right. |
| 9 | `side__head.png` | side__head | The same head in profile facing screen right. |
| 10 | `expression__neutral.png` | front__head | = image 7 (copy it). |
| 11 | `expression__focused.png` | front__head | Same head and framing as 7; eyes looking down at a ball, brows slightly lowered, lips pressed together. |
| 12 | `expression__happy.png` | front__head | Same; a warm open smile. |
| 13 | `expression__cheering.png` | front__head | Same; a big open-mouthed grin, eyebrows raised (the "Victorious" mood without the fist). |
| 14 | `expression__disappointed.png` | front__head | Same; brows raised in the middle, mouth turned down, eyes down (no hand on the head). |
| 15 | `expression__surprised.png` | front__head | Same; eyes wide, brows high, small open mouth. |
| 16 | `front__upper_arm_l.png` | front__upper_arm_l 170x400 | Matthew's LEFT upper arm hanging straight down, front view: shirt sleeve from a rounded shoulder end to just above the elbow, the rolled cuff NOT included. |
| 17 | `front__upper_arm_r.png` | front__upper_arm_r | The same for the RIGHT arm (mirror of 16, light still from the upper left). |
| 18 | `front__forearm_l.png` | front__forearm_l 150x340 | LEFT forearm hanging straight down: the rolled sleeve cuff at the top (rounded elbow end), bare forearm to the wrist; **no hand**, cut off cleanly at the wrist with a slightly rounded end. |
| 19 | `front__forearm_r.png` | front__forearm_r | The same for the RIGHT forearm. |
| 20 | `front__hand_l.png` | front__hand_l 150x200 | LEFT hand in a white golf glove, **closed in a golf grip around an invisible vertical shaft** (the shaft is not drawn; the curled fingers leave a round gap), seen from the front, wrist at the top. |
| 21 | `front__hand_r.png` | front__hand_r | RIGHT hand, bare, closed in the same grip around an invisible vertical shaft, wrist at the top. |
| 22 | `front__thigh_l.png` | front__thigh_l 220x470 | LEFT trouser leg from the hip to just below the knee, hanging straight, front view, rounded at the top, slight knee crease. |
| 23 | `front__thigh_r.png` | front__thigh_r | The same for the RIGHT leg. |
| 24 | `front__shin_l.png` | front__shin_l 180x420 | LEFT trouser leg from the knee to the hem, hanging straight, front view; the hem ends where the shoe begins (no shoe). |
| 25 | `front__shin_r.png` | front__shin_r | The same for the RIGHT leg. |
| 26 | `front__foot_l.png` | front__foot_l 220x160 | LEFT brown leather golf shoe seen from the front, toe turned a little outwards (towards screen right), the ankle opening at the top, flat sole. |
| 27 | `front__foot_r.png` | front__foot_r | RIGHT shoe, the same, toe turned a little towards screen left. |
| 28 | `club__iron7.png` | 170x1000 | A 7-iron, perfectly straight and vertical, grip at the top, clubface pointing screen right, graphite style, nothing else. |
| 29 | `club__driver.png` | 200x1200 | A driver, same rules. |
| 30 | `club__wedge.png` | 170x960 | A sand wedge, same rules. |
| 31 | `club__putter.png` | 200x920 | A blade putter, same rules. |
| 32 | `front__aposes.png` (optional) | assembly_guide | The full figure in this standard pose (arms hanging a little away from the body, feet hip-width apart), front view, 1600+ px tall, no markers - a consistency check and a fallback source to cut parts from. |

### Required dimensions and proportions (summary)

* Assembled figure: 1600 px sole to head top. Head (neck to top of skull) 250 px; shoulder width 360 px; upper arm
  281, forearm 240, hand (wrist to grip centre) 95; thigh 360, shin 325; hips 170 apart.
* Each part image: at least its template canvas size, the part filling the height like the template.
* The positions of the joints in every image are shown on its template (red pivot, blue tip). If a generator places
  them differently, add the real pixel positions to `pivots.json` (format in import_parts.py) and the importer aligns
  them exactly.

### Checks I run when the images come back

`import_parts.py` (background removal, scaling, no upscaling) -> `validate_character.py` (no errors) ->
`tests/test_rig2d.gd` with the package -> in-game captures at every key pose, portrait and landscape -> a
before/after sheet and a recorded swing for you to approve.
