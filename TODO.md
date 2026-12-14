# TODO

## Decided

- Visualisation: perspective and stereographic, morphing within each polytope's slot.
- Elements: steel tubes and joints, optionally translucent faces or one ring of solid-looking cells.
- Motion: Hopf-aligned isoclinic rotation (Petrie double rotation for the 5-cell) + slow drift.
- Extras: info card, clock, slideshow of all six, options sheet.
- Fly-through: stop rotation → camera to projection centre → 360° pan → withdraw; off / 120+600 / all. Tempo: Animation (hold, fades, morph), Pan, Motion (approach, withdraw), Rotation (ω; spin-up/down ∝ √ω), Ring (hold only).
- Packaging: ExtensionKit `.appex` (private API) inside a stub `/Applications/Polychora.app`. Legacy `.saver` kept as `make install-legacy`; its host clipped the canvas to the wrong display's size on the secondary monitor (~30% of sessions), which nothing inside the bundle could fix.

## Now

- [ ] Collect reviews from people running it on other Macs (first-launch flow on a clean machine, base M1/M2 frame rates, 60 Hz and 144 Hz displays).

## Later

- [ ] Theme backgrounds, phase 2 (scenes; background stays out of the perspective → stereographic morph):
  - [ ] Cosmos: Hubble-like star fields, nebulae, galaxies. Parallax during the fly-in, scene rotation for the pan, optional gravitational lensing.
  - [ ] Gallery: an infinite, Escher-style lit corridor of mathematical art. A real 3D scene, dynamically rendered; parallax or a backdrop cylinder can't cover the pan.
  - [ ] Cyber: remastered retro xscreensaver look. Floating equations, gear arcs and cube tessellations with background bokeh; info panels drawn as a HUD frame.
  - [ ] Void: pure black, a faint distant slate-grey 3D perspective grid as scale anchor, and a minimal distant key light.
- [ ] The 41 non-prismatic irregular uniform convex polychora
    - [ ] A₄ family (8)
        - Rectified 5-cell
        - Bitruncated 5-cell
        - Runcinated 5-cell
        - Cantellated 5-cell
        - Truncated 5-cell
        - Runcitruncated 5-cell
        - Cantitruncated 5-cell
        - Omnitruncated 5-cell
    - [ ] B₄ family (10)
        - Truncated 16-cell
        - Rectified tesseract
        - Bitruncated tesseract
        - Runcinated tesseract
        - Cantellated tesseract
        - Runcitruncated 16-cell
        - Truncated tesseract
        - Runcitruncated tesseract
        - Cantitruncated tesseract
        - Omnitruncated tesseract
    - [ ] F₄ family (9)
        - Rectified 24-cell
        - Bitruncated 24-cell
        - Runcinated 24-cell
        - Cantellated 24-cell
        - Truncated 24-cell
        - Runcitruncated 24-cell
        - Cantitruncated 24-cell
        - Omnitruncated 24-cell
        - Snub 24-cell
    - [ ] H₄ family (13)
        - Rectified 600-cell
        - Truncated 600-cell
        - Rectified 120-cell
        - Cantellated 600-cell
        - Bitruncated 120-cell
        - Cantitruncated 600-cell
        - Runcinated 120-cell
        - Cantellated 120-cell
        - Runcitruncated 600-cell
        - Truncated 120-cell
        - Runcitruncated 120-cell
        - Cantitruncated 120-cell
        - Omnitruncated 120-cell
    - [ ] Non-Wythoffian (1)
        - Grand antiprism
- [ ] The 10 regular star polychora, if rendering is feasible
    - Icosahedral 120-cell {3, 5, 5/2}
    - Small stellated 120-cell {5/2, 5, 3}
    - Great 120-cell {5, 5/2, 5}
    - Grand 120-cell {5, 3, 5/2}
    - Great stellated 120-cell {5/2, 3, 5}
    - Grand stellated 120-cell {5/2, 5, 5/2}
    - Great grand 120-cell {5, 5/2, 3}
    - Great icosahedral 120-cell {3, 5/2, 5}
    - Grand 600-cell {3, 3, 5/2}
    - Great grand stellated 120-cell {5/2, 3, 3}
- [ ] When more polytopes ship: show the tree (replacing Fly-through), and expose family hue ranges rather than one slider per leaf.

## Done

- [x] Refresh the README for v1.1.0, regenerate the Ink 120-cell resin thumbnails with `make thumbnail`, and remove the ten obsolete rendering trials from the repository root.
- [x] [Polychora v1.1.0](https://github.com/jingcshi/polytope_saver/releases/tag/v1.1.0) (build 4): updated installation guide and Apple Silicon zip. All 37 tests passed; verified the extracted host and extension signatures, versions, architectures and Metal resources.
- [x] (v1.1) Display P3 for SDR, EDR, swatches and PNGs. Signature and Disco palettes share hue-preserving OKLCH gamut mapping and a selective green/cyan boost (`Theme.greenCyanBoost`). Verified P3 output beyond sRGB, overlay profiles, EDR switching and colour-managed comparisons of all four frame-only themes.
- [x] Replied privately about [issue #1](https://github.com/jingcshi/polytope_saver/issues/1) (motion vs. rotation speed; new colour options).
- [x] Clear resin: separate perspective crystal and stereographic hard-candy responses, interpolated through the morph. Exit facets return coloured light without a diffuse fill. Tune the paired `kResin…` constants in `Shaders/Polychora.metal` and theme overrides in `Theme.swift`. Acrylic remains the softer default cell material.
- [x] Inset comparison: retain optional 0.92 scale about each 4D centroid for clearer separation. General → Inset cells replaces the experiment, migrates its setting and defaults to exact geometry.
- [x] Perspective cell flashes: use zero thickness for a missing exit at a flat projection and fade resin outlines through the front/back swap. Interleave back/front draws per cell so overlapping cells cannot evict each other's exits.
- [x] Offscreen Metal regressions: 8- and 16-cell crossings with both materials, internal resin colour without diffuse fill, and straight vs curved tube detail.
- [x] Ring scheduling: defer a hand-over that cannot finish before the camera starts moving. A fly-through holds a complete ring; disco drift still follows spin. Regression covers short and long spin-downs.
- [x] Fractional pacing: use whole refresh intervals without truncating the resulting rate (30 fps requested on 144 Hz → 28.8 fps).
- [x] Preview: share material, inset, detail, theme and surface adjustments between snapshots and benchmarks. Replay the camera and highlight clocks with `--timeline`. Interactive `a` switches material, `x` switches inset and `h` reports settings.
- [x] Release preparation: document preview tuning and the four tabs separately from the 1.0.0 download. Verified release builds, Metal library, 31 tests, four tab layouts and offscreen rendering including the 600-cell fly-through at 937 s.
- [x] Four-tab options sheet (General / Colors / Tempo / Advanced), per-tab restore, five speed controls, adjustable MSAA, surface detail, HDR and frame rate. Migrate 1.0 `flyThrough` and `frameColors` settings.
- [x] Polytope taxonomy (`Taxonomy.swift`): inherited visibility and fly-through modes, hue ranges by family. `PolytopeTreeView` stays hidden until more families ship (`--sheet out.png --tree`).
- [x] Per-polytope OKLCH hues, Disco palette (golden angle, drifting 6°/s while rotating), optional frame colours, per-theme intensity and optical density.
- [x] Rendering review (`references/polytope_saver_rendering_review_for_opus.md`): face-connected rings (16-cell 2×8, 600-cell 20×30), staged hand-over, per-theme context dimming released during fly-through, enclosing-cell attenuation and adaptive curved tubes.
- [x] Cast-steel frame and weighted blended transparency. Faces morph from glass to bubbles; acrylic cells soften into jelly. One ring at a time (one cell for the 5-cell).
- [x] Round glow: measure thickness against the cell's own back faces, ignoring frame depth. Use a sphere estimate only for missing exits near stereographic projection.
- [x] v1.0.0 release: Apple Silicon, ad-hoc signed. `make release` → `build/Polychora-1.0.0.zip`; guide in `INSTALL.md`.
- [x] Dissolve transition (4D noise on unrotated coordinates; faces leave first; per-theme highlight front). The plain fade is kept as deprecated.
- [x] Pixel-floor antialiasing (0.7 px tubes, 0.9 px spheres, alpha-to-coverage); tubes and spheres 20% thinner.
- [x] Overlay billiard drift for burn-in protection.
- [x] Keyring framing: a cell centroid at the projection pole, so no vertex reaches it (tested).
- [x] EDR output with per-theme highlight gain and peak; dusk Sky; Brass halo at 50%.
- [x] Appex preview detection verified. The thumbnail gives `preview (no didstart, Settings in front)`; the Preview button and a hot corner give `full (didstart)`. Rule: `com.apple.screensaver.didstart` within 3 s of attach means full; otherwise wait 0.3 s, and System Settings frontmost means preview.
- [x] Theme backgrounds, phase 1: Sky added (two light, two dark themes). Ink and Sky have a horizontal glow band, calibrated. Porcelain and Brass have a warm backlight halo and a rim light; Porcelain as designed, Brass's halo cut to 65%.
- [x] Options sheet sized by its contents (fixed control widths) so System Settings no longer clips it.
- [x] Appex verified on macOS 27 with built-in + DELL: no display dysfunction over 20 hot-corner triggers and 20 settings previews (legacy host's wrong-canvas and post-rapid-trigger blackouts are gone).
- [x] Verified that the options sheet closes via `configureSheetDidEnd` and the host app's activation (PaperSaver) works.
- [x] Speed constants calibrated: spin 2 s × √ω, approach/withdraw 9 s, pan 36 s, hold 60 s (all at speed 1); slider range ¼×–4×.
- [x] Fly-through tuned
- [x] Faces and cells drawn in a single-sample pass after the 4× MSAA frame pass (colour and depth resolved), cutting 600-cell stereographic faces from 4.4 to 3.1 ms GPU at 3456×2234. "Target frame rate" option (default 60) for less capable Macs: every whole divisor of a mainstream refresh rate (60, 75, 100, 120, 144, 165, 180 Hz) within 30–180 (lower rates are a symptom, not a target), with a live readout and a tooltip; display links only run at divisors of the refresh rate, so other values fall to the next lower one (90 on 120 Hz runs at 60). Below 120, animation time advances in whole refresh intervals and frames present at even spacing (`present(afterMinimumDuration:)`).