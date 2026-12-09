# Touch Golf roadmap (recommended)

Status today: one fully playable procedurally generated hole (this repository, `0.1.0-poc`), desktop-tested only.

## Phase 1 - prove it on phones (2-3 weeks)
* Android APK + iOS TestFlight build through CI (Touch One / Touch Chess workflow pattern, cached engine).
* Real-device tests: frame rate, heat, memory, touch feel on a mid-range Android and an older iPhone.
* Optimisations from docs/PERFORMANCE.md in measured order (tree cards + LOD, terrain LOD, render scale).
* Swing feel tuning with players (pull length, flick sensitivity, one-button mode, left-handed option).

## Phase 2 - art and characters (in parallel, depends on studio assets)
* Studio pencil / paper textures and palette into the shader set; illustrated tree cards; UI theme.
* Character pipeline: first AI-created golfer imported, retargeted to the humanoid profile, slots for body / face /
  clothing; first motion set (address, swing, chip, putt, watch, celebrate, frustration).

## Phase 3 - a course
* Generator: par 3 / 4 / 5 variety, doglegs both ways, more hazard types (creeks, OB lines), green complexes.
* 9 / 18-hole course packs (compact files), scorecard across holes, stroke play.
* Optional spin control polish, putting aids (preview line, slope read), camera presets per shot type.
* Touch Smart Audio: swing, impact, bounce, cup, crowd and short spoken lines (original recordings only).

## Phase 4 - play together
* Touch Share v2 integration: lobby / invitation codes, compact shot frames (club, power, accuracy, spin, seed) plus
  authoritative rest position, turn order, reconnection via log replay, the established top-bar status UI.
* Cross-platform Android <-> iOS tests on devices.

## Phase 5 - real-world and shared courses
* Offline OSM import tool -> TGH1 (validation, manual fixes, ODbL attribution, legal review of names).
* Course downloads from a static host (no server costs), sharing a course or seed over Touch Share.
* Touch Character Studio: custom golfers from photos (stylised face textures), sharing golfers.

## Phase 6 - store readiness
* Credits screen with all licences (Godot, OpenFairway, Outfit, OSM where used), privacy review (photos stay on device).
* Accessibility (one-button swing, colour-safe palette, text sizes), localisation, store assets.
