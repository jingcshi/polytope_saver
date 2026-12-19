# TODO

## Decided

- Visualisation: perspective and stereographic, morphing within each polytope's slot.
- Elements: steel tubes and joints, optionally translucent faces or a selection of cells. Reserve “ring” for a verified face-connected cycle.
- Motion: Hopf-aligned isoclinic rotation (Petrie double rotation for the 5-cell) + slow drift.
- Extras: four-corner info card, clock, configurable slideshow, options sheet.
- Fly-through: stop rotation → camera to projection centre → 360° pan → withdraw; per family or polytope. Tempo: Animation (hold, fades, morph), Pan, Motion (approach, withdraw), Rotation (ω; spin-up/down ∝ √ω), Ring (hold only).
- Packaging: ExtensionKit `.appex` (private API) inside a stub `/Applications/Polychora.app`. Legacy `.saver` kept as `make install-legacy`; its host clipped the canvas to the wrong display's size on the secondary monitor (~30% of sessions), which nothing inside the bundle could fix.

### Delivery levels

Apply these cumulative levels to each new or revisited polytope. Each presentation should reveal a mathematical property through the image and motion.

1. **Standard slideshow.** Full v1.1.0 treatment: perspective and stereographic projections with their morph, frame, faces and cells, rotation, fly-in and pan, dissolve, and Ink, Sky, Porcelain and Brass. True cross-sections will eventually join this baseline.
2. **Enhanced standard slideshow.** Level 1 plus presentations within the same slot: distinguish face or cell types by colour, stage entries or exits, show a shape-specific decomposition and adapt the info card. For the rectified tesseract, reveal cuboctahedra, then tetrahedra, then a mixed neighbourhood showing their interlock.
3. **Dedicated single-polytope slides.** Level 2 plus standalone views of a construction, dual or internal structure beyond the usual rings. This includes Relations that belong to one object.
4. **Relations between polytopes.** Level 3 plus slides linking multiple objects by truncation, stellation, alternation, compound decomposition or other transformations. Redesign slideshow progression before introducing these links. Distinguish intermediate geometry from uniform endpoints.

## Now

### v1.2 — Beyond regularity

- [x] Generalise geometry, incidence and selection before adding any new polytopes (see Done).
- [x] Rectified and truncated tesseracts (level 2).
- [x] Rectified 24-cell (level 2).
- [x] Grand antiprism (level 2).
- [x] Void: true-black background, minimal key light and reflections.
- [x] Activate the polytope selection tree in place of Fly-through presets; offer a flat list for base hues.

### Feedback

- [ ] Collect reviews from people running it on other Macs (first-launch flow on a clean machine, base M1/M2 frame rates, 60 Hz and 144 Hz displays).

## Later

### v1.3 — Hidden structures

- [ ] Snub 24-cell: reveal the icosahedra exposed by removing an inscribed 24-cell from the 600-cell.
- [ ] Single-object Relations (level 3): duality, constructions and internal compounds.
- [ ] Redesign progression for multi-object Relations (level 4), preserving orientation across related slides. Explore complementary 16-cells in a tesseract and five 24-cells in the 600-cell.
- [ ] When progression changes, move the selection tree and programme controls to a Slideshow tab.
- [ ] Cosmos: star fields, dust and nebulae, subtle parallax on approach, rotation during the pan. Keep the environment independent of the projection morph.
- [ ] Lightweight context rendering. Profile active and background geometry separately, including sustained dual-display use.

### v1.4 — The regular stars

- [ ] Start with convex individual cells: icosahedral 120-cell, grand 120-cell and grand 600-cell. Validate intrinsic incidence independently of the convex hull.
- [ ] Winding-aware tessellation: distinguish structural edges from intersections and triangulation.
- [ ] Exhibit the other seven Schläfli–Hess polychora as intersecting sheets with explicit fill semantics.
- [ ] Cyber: an instrument display driven by the actual symmetry, rotation, selection and projection.

### v1.5 — Sections

- [ ] True 3D hyperplane sections through 4D geometry, eventually part of the standard slideshow.
- [ ] Gallery: a 3D corridor of mathematical art, with reflections, parallax and full 360° pans.
- [ ] Extend the convex uniform families.
- [ ] Investigate multi-interval resin and optical depth for self-intersecting star cells.

### Subsequent releases

- [ ] Complete the 41 additional non-prismatic convex uniform polychora.
- [ ] Scale rendering to the largest H₄ forms; refine materials, presentation and performance.
- [ ] Curated programmes alongside the tree: The Six Classics, All Sixteen Regulars, Dualities, Exceptional Forms and Stars.

### Catalogue reference (including the milestones above)

- 41 additional non-prismatic convex uniform polychora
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
    - [x] Non-Wythoffian (1)
        - Grand antiprism
- 10 regular star polychora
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

## Done

- [x] [Polychora v1.2.0](https://github.com/jingcshi/polytope_saver/releases/tag/v1.2.0) (build 5): Apple Silicon zip and updated installation guide. All 62 tests passed; verified extracted host and extension signatures, versions, architectures and Metal resources.
- [x] (v1.2) Void: undithered black, cool steel and reduced Crystal gloss.
- [x] (v1.2) Crystal and Gel: default to Crystal in the saver and preview, preserving stored material choices. Gel combines coloured transmission, front and back lighting, a soft rim and nested highlights across both projections. Tune `kGel…` in `Shaders/Polychora.metal` and `Theme.Gel` in `Theme.swift`.
- [x] (v1.2) Rectified and truncated tesseracts: midpoint and equal-edge cuts, staged cell families and a tetrahedron with its four neighbours.
- [x] (v1.2) Rectified 24-cell: alternate cuboctahedra and cubes, then show the six square interfaces around one cube.
- [x] (v1.2) Grand antiprism: remove two orthogonal great decagons of the 600-cell. Present both rings singly and linked, then their 200 wall tetrahedra and the 100 between them in groups.
- [x] (v1.2) General: inherited Hide / View only / View and fly-through. Colors: one base hue per polytope in tree order. All ten forms use the existing progression and four tabs.
- [x] (v1.2) Pair each ringed diagram with the extended Schläfli symbol to its right. List faces before cells.
- [x] (v1.2) Four-corner info card. One-line element counts, selection-aware emphasis and an optional slide caption. Regular forms retain Schläfli symbols; templates support star χ and optional density, uniform composition with ringed diagrams, and exceptional structures.
- [x] (v1.2) Generalised geometry, incidence and selection for the six classics. Derive adjacency and frame membership from oriented polygon boundaries, distinguish rotation orbits from verified rings, and reuse cell meshes across overlapping selections. Removed the 32-selection mask limit. All 43 tests passed; 42 preview PNGs matched the pre-change renders byte for byte.
- [x] Refresh the README for v1.1.0, regenerate the Ink 120-cell resin thumbnails with `make thumbnail`, and remove the ten obsolete rendering trials from the repository root.
- [x] [Polychora v1.1.0](https://github.com/jingcshi/polytope_saver/releases/tag/v1.1.0) (build 4): updated installation guide and Apple Silicon zip. All 37 tests passed; verified the extracted host and extension signatures, versions, architectures and Metal resources.
- [x] (v1.1) Display P3 for SDR, EDR, swatches and PNGs. Signature and Disco palettes share hue-preserving OKLCH gamut mapping and a selective green/cyan boost (`Theme.greenCyanBoost`). Verified P3 output beyond sRGB, overlay profiles, EDR switching and colour-managed comparisons of all four frame-only themes.
- [x] Replied privately about [issue #1](https://github.com/jingcshi/polytope_saver/issues/1) (motion vs. rotation speed; new colour options).
- [x] Crystal: separate perspective crystal and stereographic hard-candy responses, interpolated through the morph. Exit facets return coloured light without a diffuse fill. Tune the paired `kCrystal…` constants in `Shaders/Polychora.metal` and theme overrides in `Theme.swift`.
- [x] Inset comparison: retain optional 0.92 scale about each 4D centroid for clearer separation. General → Inset cells replaces the experiment, migrates its setting and defaults to exact geometry.
- [x] Perspective cell flashes: use zero thickness for a missing exit at a flat projection and fade resin outlines through the front/back swap. Interleave back/front draws per cell so overlapping cells cannot evict each other's exits.
- [x] Offscreen Metal regressions: 8- and 16-cell crossings with both materials, internal resin colour without diffuse fill, and straight vs curved tube detail.
- [x] Ring scheduling: defer a hand-over that cannot finish before the camera starts moving. A fly-through holds a complete ring; disco drift still follows spin. Regression covers short and long spin-downs.
- [x] Fractional pacing: use whole refresh intervals without truncating the resulting rate (30 fps requested on 144 Hz → 28.8 fps).
- [x] Preview: share material, inset, detail, theme and surface adjustments between snapshots and benchmarks. Replay the camera and highlight clocks with `--timeline`. Interactive `a` switches material, `x` switches inset and `h` reports settings.
- [x] Release preparation: document preview tuning and the four tabs separately from the 1.0.0 download. Verified release builds, Metal library, 31 tests, four tab layouts and offscreen rendering including the 600-cell fly-through at 937 s.
- [x] Four-tab options sheet (General / Colors / Tempo / Advanced), per-tab restore, five speed controls, adjustable MSAA, surface detail, HDR and frame rate. Migrate 1.0 `flyThrough` and `frameColors` settings.
- [x] Polytope taxonomy (`Taxonomy.swift`): inherited visibility and fly-through modes, hue ranges by family.
- [x] Per-polytope OKLCH hues, Disco palette (golden angle, drifting 6°/s while rotating), optional frame colours, per-theme intensity and optical density.
- [x] Rendering review (`references/polytope_saver_rendering_review_for_opus.md`): face-connected rings (16-cell 2×8, 600-cell 20×30), staged hand-over, per-theme context dimming released during fly-through, enclosing-cell attenuation and adaptive curved tubes.
- [x] Cast-steel frame and weighted blended transparency. Faces morph from glass to bubbles. One ring at a time (one cell for the 5-cell).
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