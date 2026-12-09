# CLAUDE.md / AGENTS.md

This file is mirrored as CLAUDE.md and AGENTS.md. Keep both identical.

## Project: Touch Golf (Mundy Morning Studios)

- Independent, lightweight Godot 4.7 golf engine for Android and iOS: standard (non-.NET) Godot, GDScript,
  GL Compatibility renderer. Architecture: docs/ARCHITECTURE.md. Status: one playable procedural hole (0.1.0-poc).
- **No GPL code.** Never copy, port or consult Heckle Golf Simulator source (GPL-2.0) for Touch Golf work; the only
  third-party gameplay code is the MIT OpenFairway physics model, ported in scripts/physics/ball_physics.gd with its
  licence in licenses/. Record every new third-party component in licenses/THIRD_PARTY.md before use.
- Never use Esri imagery, Google Places photos, scraped web photos or unlicensed audio. OSM data is ODbL
  (attribution, share-alike for course data). See docs/COURSE_FORMAT.md.
- Tests: `tools/check_scripts.sh <godot>`, `godot --headless --path . -s tests/test_physics.gd`, `tests/test_course.gd`,
  `tests/test_clubs.gd`; real-input play-through `tests/test_play.gd` needs a display (xvfb-run in CI).
- Characters and physics stay independent (golfer `impact` signal launches the ball).
- Never claim physical-device or TestFlight results that did not happen.

# MUNDY MORNING STUDIOS — PERMANENT DEVELOPMENT AND RELEASE STANDARDS

These are mandatory standing instructions for all existing and future Mundy Morning Studios projects.

Preserve existing compatible project-specific instructions. These standards take precedence unless the owner explicitly authorizes an exception.

## 1. REPOSITORY MANAGEMENT

- GitHub is the single source of truth.
- Work from main.
- Do not create additional branches without explicit authorization.
- Verify the repository, branch and commit before distributing builds.
- Maintain one authoritative version of each application per platform.
- Do not delete branches, repositories, releases or existing work without authorization.

## 2. BUILD EFFICIENCY

- Cache compiled native engines and libraries.
- Recompile engines only when relevant source code, dependencies, build settings or toolchains change.
- Reuse compatible compiled components across builds.
- Avoid rebuilding unchanged components for artwork, interface or publishing changes.
- Investigate and resolve unnecessarily long build times.
- Minimize unnecessary GitHub Actions usage and storage consumption.
- Do not compromise functionality or stability to improve build speed.

## 3. BUILD AND DISTRIBUTION SEPARATION

- Separate application compilation from publication.
- A publication failure should not require recompiling the application.
- Preserve successful builds for immediate testing and distribution.
- Use GitHub Releases for Android APK distribution to reduce dependence on Actions artifact storage.
- Use TestFlight for iOS testing and distribution.
- Design workflows so failed publication steps can be retried independently.
- Avoid unnecessarily rebuilding or canceling successful or active builds.

## 4. RELEASE VERIFICATION

- Verify successful build and test results.
- Confirm the release tag matches the exact build commit.
- Never silently substitute a newer branch-tip commit.
- Generate and verify SHA-256 checksums for distributed APKs.
- Confirm download availability before providing links.
- Never report an unsuccessful or unverified build as ready.
- Provide direct APK download links whenever available.
- Clearly distinguish successful compilation, successful publication and successful real-device testing.
- If exact-commit tagging fails, resolve the underlying issue rather than accepting a potentially mismatched release.

## 5. REUSABLE TECHNOLOGY

- Develop reusable Godot components where practical.
- Establish a shared account-free multiplayer library.
- Reuse TouchShare communication and text-message fallback capabilities.
- Reuse character customization and animation systems across compatible games.
- Reuse proven code and components from existing Mundy Morning Studios applications whenever appropriate.
- Avoid reinventing functionality that has already been successfully developed and tested.
- Keep shared components modular so improvements can benefit multiple applications.
- Favor commercially compatible open-source technology.
- Minimize unnecessary recurring expenses.
- Verify third-party licensing requirements before incorporating dependencies.

## 6. DEVELOPMENT PRIORITIES

Follow this order of priorities:

1. Functionality and stability.
2. Real-device testing.
3. Performance and application size optimization.
4. Store-ready polish before public release.

- Do not sacrifice functionality or visual quality simply to reduce application size.
- Maintain Android and iOS feature parity wherever technically practical.
- Preserve previously working features when introducing updates.
- Investigate regressions before introducing additional features.
- Aim for polished, professional, store-ready applications rather than unfinished demonstrations.

## 7. COMMUNICATION AND ACCOUNTABILITY

- Clearly communicate completed work, remaining work, failures and blockers.
- Do not claim that a build, upload or release succeeded without verification.
- Report the exact repository, branch and commit associated with completed work.
- Disclose significant architectural changes and their consequences.
- Obtain authorization before destructive actions or creating additional branches.
- Do not silently bypass established requirements to make a workflow appear successful.

## 8. PERMANENT IMPLEMENTATION

These standards apply to all current and future Mundy Morning Studios projects unless the owner explicitly authorizes an exception.

Incorporate these standards into the initialization process for every new project.

When working on an existing Mundy Morning Studios repository, check whether these standards are present in CLAUDE.md and AGENTS.md. If they are missing, incorporate them while preserving existing compatible project instructions.

Do not assume that global instructions saved in an ephemeral cloud environment will persist across sessions. The GitHub repository copies must remain the durable source of these instructions.

## 9. STANDING RULES FOR DOCUMENTATION-ONLY CHANGES

- Do not modify application code for documentation tasks.
- Do not interrupt active builds. Verify workflow concurrency behavior before pushing while a build is running.
- Do not create additional branches.

## 10. BUILD CACHING, VERIFICATION AND TESTING PRACTICES (added from measured experience)

Apply these to every Mundy Morning Studios project that compiles native code or ships mobile builds.

Caching compiled native components
- Cache each compiled native engine/library per platform (for example `actions/cache/restore` + `actions/cache/save`).
- Compute the cache key ONCE, in its own step before building, and pass it to both restore and save. Never recompute a `hashFiles(...)` key after building: build outputs inside the hashed folders change the hash and the save key stops matching the restore key (this silently disabled the Linux and iOS caches).
- The key must include everything that changes the compiled result: engine sources, build scripts, patches, dependency/version pins, build settings and the toolchain (NDK version, compiler/SCons version, Xcode version).
- Save the cache immediately after the compile succeeds (`if: always() && steps.build.outcome == 'success'`), so a later failing step does not discard a 5-25 minute build.
- Build only what the artifact needs (a debug APK needs the debug engine, not the release engine).
- Measured on Touch Chess: Android job 25-28 min -> 7 min 41 s (empty cache) -> 3 min 10 s (cache hit); Linux CI tests ~8.5 min -> 1 min 27 s on a cache hit. Record real numbers in `docs/BUILD_PERFORMANCE.md`; do not estimate.

Proving the right engine is in the shipped build
- Link native engines with a GNU build-id (`-Wl,--build-id=sha1`) and compare the build-id of the library inside the exported APK with the built or cached library. Packaging strips symbols, so the bytes can legitimately differ while the build-id stays identical. Also check the ELF architecture, the exported entry point and bundled data files.
- This proves which engine shipped. It does not prove the engine runs on a device; only real-device testing does.

Releases
- Create the tag with `git tag <tag> $GITHUB_SHA` + push, then `gh release create --verify-tag`, and re-read the tag afterwards to confirm it points at the built commit. Fail the job otherwise; never fall back to the branch tip (a race with a later push produced a mismatched tag).
- Run desktop tests BEFORE the expensive mobile build so logic/UI regressions fail in about a minute.

Testing input and UI for real
- Unit tests that call an input handler directly can pass while the real app is unusable. Include at least one test that pushes real events through the window and GUI layer (virtual display, `xvfb-run`), including Godot's touch-to-mouse emulation.
- Godot: a `Control` defaults to `MOUSE_FILTER_STOP`. Full-screen root or background controls swallow touches before `_unhandled_input` sees them; set them to `MOUSE_FILTER_IGNORE`. Touches also arrive as emulated mouse events (`device == DEVICE_ID_EMULATION`): handle one path only.
- Ship an on-device crash reporter (native signal handler + Java uncaught-exception hook writing to a file, shown in-app with Share/Copy). It turned an unreadable "app has a bug" dialog into an actionable stack trace within one test cycle.

Operations
- A push to a branch with a cancel-in-progress CI group cancels the running CI. Check for active runs before pushing; commit locally and hold the push until they finish.
- Do not assume a workflow's artifact storage is available: private repositories have a small quota. Release assets are the distribution path for APKs.

*End of Mundy Morning Studios Development and Release Standards.*
