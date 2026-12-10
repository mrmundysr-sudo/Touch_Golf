# Character artwork production: what we learned from Matthew v2

Matthew v2 is the first character made to the Touch Character Standard v2 (docs/CHARACTER_STANDARD.md), drawn by
ChatGPT from docs/ART_GENERATION_PROMPTS.md (December 2026). This document records how every asset fared, how each
problem was corrected, and what to change so the next character is faster.

**Result:** all 32 delivered assets are usable. None needed regenerating. Every correction is a step in a recipe
(`tools/character/recipes/matthew_v2.json`), so the character rebuilds from the raw art with one command:

```
python3 tools/character/prep_art.py tools/character/recipes/matthew_v2.json art_source/matthew_v2 /tmp/prep
python3 tools/character/import_parts.py /tmp/prep assets/characters2d/matthew --id matthew --name Matthew \
        --clubs-out assets/characters2d/shared/clubs
python3 tools/character/validate_character.py assets/characters2d/matthew
```

## 1. Asset-by-asset review

| # | Asset | Verdict | Correction applied (recipe op) |
|---|---|---|---|
| 01 | front torso | good: sleeveless, correct pocket side, belt drawn | background removed; pivot set at the hip joint below the belt (image padded) |
| 02 | 3/4 torso | **faced screen LEFT** (buttons left of centre, armhole on the right); empty dark armhole | `mirror`; armhole covered with shirt fabric from lower down (`patch`); colour matched to the front torso |
| 03 | side torso | good facing (buttons on the right edge); large empty dark armhole | `patch` the armhole; colour matched |
| 04 | front pelvis | drawn as **shorts with leg hems** | bottom faded (`fade`), so the hems dissolve into the thighs underneath |
| 05 | 3/4 pelvis | faced screen left | `mirror`, `fade`, colour matched |
| 06 | side pelvis | good | `fade`, colour matched |
| 07 | front head | very good likeness; **fake grey/white "transparency" checkerboard painted into the pixels**; neck drawn as a wide flared bust | `bg checker` mode; neck trimmed to a neck column; head drawn behind the collar (z) |
| 08 | 3/4 head | good, faces right | bottom of the neck faded |
| 09 | side head | very good, faces right | bottom of the neck faded |
| 10 | neutral | = #07, also with the painted checkerboard | as #07 |
| 11-15 | focused, happy, cheering, disappointed, surprised | expressions read clearly, **but it is a slimmer, different-looking face and hair** from #07 / the A-pose | used as delivered and aligned to the neutral head; identity drift remains (see 3.2) |
| 16-17 | upper arms | sleeve only; **tan, not the shirt's brown**; very wide | recoloured to the shirt (Lab colour transfer, `match_color`); narrowed 35 % (`scale`) |
| 18-19 | forearms | **include a rolled long-sleeve cuff** (contradicts the short-sleeved shirt); body-builder width; skin far more saturated orange than the face | cuff erased; narrowed 28 %; skin matched to the neck |
| 20 | left hand | good: gloved, closed, wrist at the top, fingers stacked along the grip | none (pivot along the fist) |
| 21 | right hand | **drawn sideways** (wrist at the lower right), **with a herringbone tweed cuff**, paler skin | cuff and far wrist erased; pivots placed on its own grip axis (the runtime rotates it onto the club); skin matched |
| 22-25 | thighs, shins | good fabric; the thigh's rounded hem at the knee left a visible notch; tiny watermark under shin L | thigh bottoms and shin tops faded; watermark dropped (`keep_largest`); slight widening to meet at the knee |
| 26-27 | shoes | good | none |
| 28-31 | clubs | right types, straight, grip up, faces right; **all drawn at the same pixel length**; the 7-iron had the painted checkerboard | `bg checker` for the 7-iron; each club's JSON carries its real length (`length_m`) and the runtime scales it |
| 32 | A-pose | good; painted background | used as the proportion reference: Matthew's joints are the A-pose scaled to 1600 px (`joints` in the recipe) |

### Problems that cost the most time

1. **Every image chose its own scale.** Parts filled their frames, so the scale factors that bring them to one
   body ranged from 0.12 (right hand) to 0.37 (torso). Fitting parts to the templates ("template fit") does not
   work for generated art. Per-image pivots (joint positions measured in each image) are essential.
2. **The A-pose and the standard figure differ.** Matthew has a shorter torso and longer legs than the standard,
   so his own joints come from the A-pose. Every character can have its own joints; the motion still fits because
   it is stored as angles.
3. **Hands.** The template asked for "wrist at the top, grip below". The left hand matched; the right hand was
   drawn sideways. The runtime now lays both drawn hands along the club shaft (fingers wrapped round it, as in a
   real grip), so a hand only needs its wrist end and its grip axis marked.
4. **Painted checkerboards.** Three images look transparent but have the checkerboard painted into the pixels.
   The prep tool has a mode that removes them.
5. **Facing.** Two of the three-quarter views faced the wrong way. Mirroring fixes it, but it must be checked for
   every turned view.

## 2. What the runtime and tools gained from this character (reusable)

* **Recipe-driven art prep** (`tools/character/prep_art.py`): background removal (white / painted checkerboard),
  mirror, rotate, crop / pad, scale, erase, fade, patch, Lab colour matching, keep-largest. Plus a `--grid` image
  for measuring pivots.
* **Per-character joints and draw order** (`character_overrides.json` from the recipe), and pivots and tips that may
  lie just outside a drawing (the importer pads).
* **Hands along the shaft** (v2 hands): test "both drawn hands on the club line in every frame" is 0.00 px.
* **Per-club props**: the character lists `props` (driver, iron, wedge, putter); the golf wrapper picks one per
  stroke and re-centres the club head on the ball.
* **Overlay rendering**: detailed art is drawn as a 2D overlay matched exactly to the 3D card (the card only casts
  the shadow). The art is crisp and anti-aliased, and it isn't re-inked or flattened by the paper post pass.
  Switch: `TG_CARD_OVERLAY=0`.
* The validator's marker check now ignores skin, hair and leather hues (it was written for graphite art).

## 3. Generate differently next time

### 3.1 Order and method
1. **Full-body A-pose first** (#32 becomes #01), approved before any part. It fixes identity, colours and
   proportions.
2. **Cut parts from the A-pose by image editing**, not as new drawings: "Using the attached A-pose, isolate ONLY
   his left forearm from the elbow to the wrist, as it appears, extend the skin 10 % past each joint, white
   background". The parts then share one scale, palette, lighting and identity.
3. Only the hidden or turned pieces need new drawings: torso without arms, 3/4 and side views, hands closed on a
   grip, expressions.

### 3.2 Expressions
Make each expression **an edit of the approved front head**: "Edit the attached image: keep the face shape, hair,
beard, lighting and framing exactly; change only the eyes, brows and mouth to <expression>". Matthew's five
expressions were drawn as new heads, and his face drifted.

### 3.3 Hands
Draw both hands **holding a bright green 2 cm dowel**, vertical, seen from the camera's side of a face-on golfer
(lead hand: back of the glove; trail hand: fingers wrapped from the target side). We key out the green, and the
dowel gives the grip axis exactly. No sleeve or cuff.

### 3.4 Wording that would have avoided each correction
| Problem | Add to the prompt |
|---|---|
| painted checkerboard | "plain flat pure-white background (#FFFFFF); do NOT draw a transparency checkerboard" |
| 3/4 view facing left | "his chest and shirt buttons are toward the RIGHT side of the image; we see his RIGHT side on the LEFT" + a facing arrow on the template |
| empty armholes | "the shirt fabric continues over the shoulder joint; no armhole opening" |
| shorts-like pelvis | "long trousers cut straight across at the top of the thighs; no leg openings or hems" |
| cuffed forearms | "bare forearm only: skin from just above the elbow to the wrist; no sleeve, no cuff" |
| sleeve-only upper arm | "short sleeve AND the bare upper arm below it down to the elbow" |
| colour drift | give the palette, measured from the A-pose: shirt #905C3A, trousers #674128, skin #E78F58, belt #5E341D (glove #EFC89D) |
| wide bust neck | "neck only, cut horizontally at the collar line; no shoulders" |
| clubs all one size | "1 px = 1 mm: a driver is 1145 px tall, a 7-iron 950, a wedge 905, a putter 870" |

### 3.5 Better templates and references
* Overlay the **A-pose silhouette** faintly on each part template, so the part's size and position on the body are
  obvious.
* Put a **facing arrow and a mini figure** on every turned-view template.
* Use **hand templates with the dowel drawn in**.
* Add a **colour swatch strip** (shirt, trousers, skin, glove, belt) to the pack.

## 4. Automation opportunities (next steps for Touch Character Studio)

1. **Automatic checks before import**:
   * painted-checkerboard detection (done in prep: `bg checker`);
   * facing detection for turned views (compare left / right silhouette mass with the front view);
   * left / right check for limbs (mirror test against the opposite part);
   * colour-palette distance per part against the A-pose.
2. **Automatic pivots**: estimate the pivot and tip from each part's alpha mask (medial axis end points, or the
   template's relative positions refined by edge fit). The recipe then only overrides the few that are wrong.
3. **One command per character**: recipe -> prepared art -> package -> validator -> assembled A-pose comparison
   -> key-pose sheet -> in-game captures (all the pieces exist; a wrapper script ties them together).
4. **Identity check for heads**: a face-embedding similarity between each head and the approved front head,
   flagging drift like Matthew's expressions. This needs an offline model; keep it a dev tool, never shipped.
5. **A pose-preview page in Character Studio**: the assembled character in five swing poses next to the A-pose,
   updated live while the recipe is edited.
