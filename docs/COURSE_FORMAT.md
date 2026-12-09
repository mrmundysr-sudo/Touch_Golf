# Compact golf course format (TGH1)

A hole is stored as data; the game rebuilds terrain, surfaces, vegetation and props from shared environment assets.
Measured: 10.2 - 11.3 KB per procedurally generated par 4 (seeds 1, 7, 99, 2024, 4242, 31337); rebuild 0.36 s on the
test iMac. A full 18-hole course is therefore ~200 KB - small enough to download, share over Touch Share, or embed in
an invitation. For comparison, one Heckle course generated from OpenStreetMap occupied 63 MB on disk.

## Contents (all little-endian, `TGHoleData.encode()`)

| Field | Encoding |
|---|---|
| magic `TGH1`, version | 4 + 1 bytes |
| hole id, par, seed | u32, u8, u32 (seed drives green micro-undulation and vegetation placement) |
| name, attribution | length-prefixed UTF-8 (attribution carries e.g. "© OpenStreetMap contributors") |
| origin, grid step, nx, nz | 2 x f32, u8 (decimetres), 2 x u16 |
| elevation | 4 m grid, centimetres, row-wise delta-coded int16, DEFLATE-compressed |
| areas | u8 count; each: kind (0 fairway, 2 green, 4 tee, 5 bunker, 6 water), u16 point count, quarter-metre delta-coded int16 points |
| tee, pin | 2 x 2 x f32 |
| playing line | u8 count + f32 pairs (aim assistance, camera, AI, tree clearance) |
| water level, wind | f32, u16 direction (deg), u8 speed (0.1 m/s) |
| vegetation | u32 seed, u8 density, u8 count + asset ids (numeric ids into the shared tree set) |
| palette id | u8 (shared environment look: season / light) |

Everything else is derived at load time: fringe (1.6 m ring), deep rough (> 52 m from the playing line), the 1 m
surface map, the 2 m height field with shaped greens, tee pads, bunker bowls with lips, pond beds and banks, tree
positions (jittered grid + clustering noise, kept 7 m clear of playing surfaces), flag, cup and tee markers.

Determinism rule: devices always build from the decoded bytes (the generator output is quantised by encoding), so
every player sees identical surfaces and trees.

## Real-world courses from OpenStreetMap (investigated; not implemented)

Pipeline (offline tool, not in the app): Overpass query for `leisure=golf_course` and `golf=*` ways -> project to a
local metric frame -> fairway / green / bunker / water / tee polygons straight into TGH1 areas, `golf=pin` / `golf=hole`
for pins and playing lines -> elevation from a public-domain DEM resampled to the 4 m grid -> `attribution` field.

Licensing and terms - must be respected before any commercial use:

* **OpenStreetMap data: ODbL 1.0.** Attribution "© OpenStreetMap contributors" visible in the app wherever imported
  courses are shown. Our TGH1 files derived from OSM are a *derivative database*: if they are distributed publicly,
  they must be offered under ODbL (share-alike). This applies to the course data only, not to the app's code or art
  (a "produced work"). Keep imported course data separate from proprietary content.
* **Overpass / public OSM servers**: fair-use only; do not query them from every player's device at scale. Convert
  courses ourselves (or on a schedule) and distribute the compact files.
* **Elevation**: USGS 3DEP (public domain, US only) is safe; AWS / Mapzen Terrain Tiles combine sources with
  attribution requirements (e.g. SRTM, GMTED, national datasets) - list them in credits; check per region.
* **Do not use** Esri World Imagery (no right to store / redistribute imagery or derive data for an app), Google Places
  photos (Maps Platform terms forbid caching / use outside Google Maps), scraped Bing / web photos, or Wikipedia
  photos without per-image licence checks. Heckle uses all of these (docs/HECKLE_EVALUATION.md).
* **Course names and likeness**: real course names, logos and trade dress can be trademarks; famous courses
  (e.g. Pebble Beach) actively license their likeness to video games. Commercial use needs legal review or generic names.
* Data quality: OSM golf mapping is incomplete (Heckle produced 16 of 18 holes for Pebble Beach and invented tee
  positions). Imported holes need a validation step and manual fixes.

## Downloads without app updates

Holes and courses are plain files: `TGHoleData.load_file(path)` / `decode(bytes)`. A course pack is a list of holes
plus metadata; it can be fetched from any static host (GitHub Releases / Pages, no server code), received over Touch
Share, or generated from a seed. Versioned format: older apps refuse newer versions cleanly.
