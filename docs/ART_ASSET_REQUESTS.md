# Visual assets that would make the work easier

> **Update (9 Dec 2026):** items 1, 2, 3 (clubs) and 4 are now specified exactly - sizes, joints, views, naming,
> templates - in **docs/CHARACTER_STANDARD.md**, with numbered ready-to-paste prompts for ChatGPT / Grok in
> **docs/ART_GENERATION_PROMPTS.md** (Matthew first). Use those; the notes below are the original rationale.

What would help most, in priority order, with the reason each one matters. Everything can stay in the studio's
graphite / colored-pencil style; transparent PNGs save a cleanup step but are not required.

## 1. Character body parts for the 2D skeleton (highest value)

The skeletal golfer currently uses parts cut from a small T-pose (about 290 px tall) with white joint markers drawn
over it. Purpose-made parts would make every character crisp and remove the cleanup.

**Per character, front view, one figure at about 1200-1600 px tall, on a plain background (or transparent):**

| Part | Notes |
|---|---|
| head (+ hair / hat) | separate from the neck line; a few hats as separate pieces if possible |
| torso | collar to belt, **without arms**; shoulders drawn so an arm can sit over them at any angle |
| pelvis | belt to crotch |
| upper arm L / R | sleeve included, a little extra at the shoulder end |
| forearm + hand L / R | hands drawn **closed in a grip** (one set) and **open** (one set) |
| thigh L / R | a little extra at both ends |
| shin L / R | knee to ankle |
| foot L / R | **separate from the shin** (shoe), so feet can stay flat while the shin tilts |

* Draw each part on its own (a parts sheet), or the full figure in an **A-pose** (arms about 45 deg down, legs slightly
  apart, nothing overlapping) - either is easy to cut.
* Please mark nothing on the drawing itself (no joint dots or bone lines); joint positions can be a separate
  layer / second image, or we place them.
* One "base body" per build (slim, average, broad, shorter / taller) with the same part list lets Touch Character
  Studio mix heads, bodies and clothing freely.
* Clothing as separate part layers (shirt torso + sleeves, trousers / shorts thighs + shins, shoes) on the base body
  makes outfits swappable without redrawing bodies.

## 2. Extra views of the same parts (improves the swing finish)

The swing is seen face-on; at the top and the finish the body turns side-on. **Torso, pelvis and head in a
three-quarter and a side view** (same scale, same joint positions) would let the rig switch views as the body
turns instead of squashing the front view.

## 3. Club and equipment as single, straight items

* Each club drawn **straight, shaft vertical, grip at the top**, on a transparent background, at a known scale
  (e.g. 1 px = 1 mm). The current sheet has the clubs leaning and overlapping, so they need rotation and
  separation.
* Ball (a few sizes), tee, flag + pole, cup, tee markers (one each, straight).

## 4. Reactions for every character (or as parts)

The drawn reaction portraits exist only for Matthew. Either reactions per character, or - better for reuse -
**heads with expressions** (neutral, happy, cheering, disappointed, surprised, focused) as separate head images for
each character, which the rig can show with any body pose.

## 5. Motion references (nice to have)

The skeleton videos were good to track. Helpful additions:
* a **clean face-on version** of each clip with the club in a contrasting colour (the tracker does not see the club;
  a bright shaft would let it be measured automatically instead of hand-keyed);
* the camera **locked off** and the character **not occluding its own arms** where possible (the tracker loses the
  arm that crosses the body);
* a **two-frame "reference pose"** at the start (A-pose) in each clip to calibrate proportions.

## 6. Environment and UI (later)

* Distant tree / hill "cards" in a few sizes for the horizon (very cheap to render).
* UI pieces as individual transparent PNGs (buttons, panels, meter, icons) rather than one sheet.
* Terrain swatches that **tile seamlessly** (the current swatches had to be blended to tile).

## Formats

PNG (RGBA where possible), sRGB, no compression artifacts. Large source files are fine - the pipeline scales and
packs them. File names that say what the part is (`riley_forearm_left_grip.png`) remove guesswork.
