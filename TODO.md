# TODO

## Decided

- Visualisation: perspective and stereographic, morphing within each polytope's slot.
- Elements: edge tubes, vertex spheres, translucent faces; no cell rendering.
- Motion: Hopf-aligned isoclinic rotation (Petrie double rotation for the 5-cell) + slow drift.
- Extras: info card, clock, slideshow of all six, options sheet.
- Fly-through: stop rotation → camera to projection centre → 360° pan → withdraw; off / 120+600 / all; speed sliders: Animation (hold, pan, fades, morph), Motion (approach, withdraw), Rotation (ω; spin-up/down ∝ √ω).
- Packaging: ExtensionKit `.appex` (private API) inside a stub `/Applications/Polychora.app`. Legacy `.saver` kept as `make install-legacy`; its host clipped the canvas to the wrong display's size on the secondary monitor (~30% of sessions), which nothing inside the bundle could fix.

## Now

- [x] v1.0.0 release, after the loose ends (round glow): Apple Silicon only (memoryless OIT targets need an Apple GPU); ad-hoc signed, so the installation guide covers Gatekeeper's "Open Anyway"; binary plus installation guide. `make release` → `build/Polychora-1.0.0.zip`; guide in `INSTALL.md`.
- [ ] Collect reviews from people running it on other Macs (first-launch flow on a clean machine, base M1/M2 frame rates, 60 Hz and 144 Hz displays).
- [x] Options sheet in four tabs (General / Colors / Tempo / Advanced), each with "Restore this tab" (General also "Restore All"); from issue #1 (wenzhang-zhang) and the bland Sky / Porcelain faces.
    - Colors: a hue slider per polytope (OKLCH degrees, swatch in the theme's cell colour); Disco palette (every face / cell its own hue, golden angle apart, drifting 6°/s on the highlight clock; face chroma floored at 0.12); "Apply colors to frame" (was Frame colors); per-theme Color intensity (chroma ×) and Opacity (optical density ×: α → 1 − (1 − α)^k), ¼×–4×.
    - Advanced: Antialiasing (Off / 2× / 4× MSAA), Surface detail (tessellation ×0.5 / 1 / 1.5), HDR (EDR) output, target frame rate, frame-rate readout. MSAA and HDR changes rebuild the pipelines at runtime.
    - Polytope taxonomy (`Taxonomy.swift`): 4D Polychora → convex regular (shipped), star regular (10), convex uniform (5 families, 41). Each node is Hide / View only / View and fly-through, inherited downwards; setting a family clears its descendants' own modes. Hue ranges partition the wheel by tree position. The tree view (`PolytopeTreeView`) is built but hidden (`ConfigureSheet.showsPolytopeTree`, preview `--sheet --tree`); until then the Fly-through popup writes presets into it.
    - 1.0 settings migrate (`flyThrough` → modes, `frameColors` → `frameColored`).
- [x] Rendering review (`references/polytope_saver_rendering_review_for_opus.md`), verified against the code:
    - Rings: the 16- and 600-cell "rings" were rotation orbits with no face contact (0 in-ring neighbours per cell). `faceRings` now merges whole orbits into single face-connected cycles: 16-cell 2×8, 600-cell 20×30; 8-, 24-, 120-cell unchanged (`RingTests`).
    - Thickness: back faces carry cell IDs (no borrowing another cell's exit where projected cells nest), ignore the frame's depth (no sphere fallback under tubes), cell size = 4D circumradius × magnification (vertex-order invariant), outward normals from a 4D step away from the centroid.
    - Solid cells tried and dropped. Clear resin is an experiment behind General → Cells.
    - Trial round: shipped context dimming (per-theme strength, released for fly-throughs), staged hand-over, enclosing-cell attenuation and 4-segment perspective tubes; travelling highlight dropped; inset cells left on the Experiments tab. Ring speed added to Tempo.
- [ ] Occasional flicker in Cells mode, apparently when projected cells cross each other on screen (WBOIT weights or back-face matching?).
- [ ] Reply to issue #1 (motion vs. rotation speed; new colour options).
- [ ] When more polytopes ship: show the tree (replacing Fly-through), and expose family hue ranges rather than one slider per leaf.
- [ ] Next release: update INSTALL.md's options table for the tabbed sheet.
- [ ] (v1.1) Wide gamut (Display P3 primaries) for more saturated palettes. `oklch()` clamps to linear sRGB, so EDR output is still sRGB-gamut: map OKLCH into P3 instead and retune chroma (greens and cyans gain most).
- [x] Polytope materials and textures (next round). Reference: the "Dimensions" film (Jos Leys, Étienne Ghys, Aurélien Alvarez), whose fly-in and pan our camera independently reproduces.
    - [x] Glass / acrylic texture, see `references/`. Agreed plan, in order:
      1. [x] Cast-steel framework (tubes and joints at 60% of the old radius): joint spheres at tube radius (seamless union), dark metal with sharp specular and a fake environment reflection from the theme gradient and glow. Neutral steel per theme (Brass stays brass); the signature hue moves to glass and cells.
      2. [x] Order-independent transparency (weighted blended), then faces: solid glass (perspective; higher alpha, face-border seams, optional screen-space refraction) blending into soft bubbles (stereographic; low alpha, strong Fresnel), driven by `stereo`. Fixes the too-transparent faces.
      3. Cells (built, verify), as an options-sheet alternative to faces ("Surfaces"): shrunk to 70% about their centroids; acrylic (Beer–Lambert absorption by thickness along the view ray: the ring's back faces are drawn first and leave their four nearest distances per pixel in tile memory, and each front face exits at the nearest one beyond it); cells fade as their centroid nears the stereographic pole blending into jelly (wrap lighting, softer specular, thin-region glow). Colouring (revised): per theme a standard and an active colour in the signature hue (`Theme.cells`); one Hopf ring (5-cell: one cell) is highlighted at a time, 6 s each with a 2 s cross-fade, on a clock that runs only while the polytope rotates. Cells now at full size (`kCellScale`); feathered shells (70% core fading out to full size) looked best but cost too much (below 80 fps, fan audible) and were removed.
    - [x] One signature color palette for each polytope: OKLCH hues red 5-cell 29°, blue tesseract 264°, yellow 16-cell 100°, magenta 24-cell 330°, cyan 120-cell 200°, green 600-cell 145° (swapped for a calmer 600-cell). Per-theme lightness and chroma in `Theme.signature`; options sheet "Edge colours: Signature / Hopf rings".
    - [x] Investigate the round glow inside some cells. Not only tetrahedral ones -- also observed in the 8-cell and even the 120-cell.
      Cause: thickness came from the chord through a proxy sphere (radius taken per triangle, centred on the projected centroid), so every cell showed a disc wherever the sphere and the cell disagreed. Now measured from the back faces (see 3.); the sphere remains only where a tube hides the back face. Acrylic gained a 0.15 opacity floor so cells that perspective flattens into plates stay visible. Cost +0.03–0.2 ms.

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

## Done

- [x] Dissolve transition (4D noise on unrotated coordinates; faces leave first; per-theme highlight front). The plain fade is kept as deprecated.
- [x] Pixel-floor antialiasing (0.7 px tubes, 0.9 px spheres, alpha-to-coverage); tubes and spheres 20% thinner.
- [x] Overlay billiard drift for burn-in protection.
- [x] Keyring framing: a cell centroid at the projection pole, so no vertex reaches it (tested).
- [x] EDR output with per-theme highlight gain and peak; dusk Sky; Brass halo at 50%.
- [x] Appex preview detection verified. The thumbnail gives `preview (no didstart, Settings in front)`; the Preview button and a hot corner give `full (didstart)`. Rule: `com.apple.screensaver.didstart` within 3 s of attach means full; otherwise wait 0.3 s, and System Settings frontmost means preview.
- [x] Theme backgrounds, phase 1: Sky added (two light, two dark themes). Ink and Sky have a horizontal glow band, calibrated. Porcelain and Brass have a warm backlight halo and a rim light; Porcelain as designed, Brass's halo cut to 65%.
- [x] Speed controls regrouped by perception: Animation / Motion / Rotation sliders (slow → fast, Flurry-style ticked sliders with captions); options sheet sized by its contents (fixed control widths) so System Settings no longer clips it.
- [x] Appex verified on macOS 27 with built-in + DELL: no display dysfunction over 20 hot-corner triggers and 20 settings previews (legacy host's wrong-canvas and post-rapid-trigger blackouts are gone).
- [x] Verified that the options sheet closes via `configureSheetDidEnd` and the host app's activation (PaperSaver) works.
- [x] Speed constants calibrated: spin 2 s × √ω, approach/withdraw 9 s, pan 36 s, hold 60 s (all at speed 1); slider range ¼×–4×.
- [x] Fly-through tuned
- [x] Faces and cells drawn in a single-sample pass after the 4× MSAA frame pass (colour and depth resolved), cutting 600-cell stereographic faces from 4.4 to 3.1 ms GPU at 3456×2234. "Target frame rate" option (default 60) for less capable Macs: every whole divisor of a mainstream refresh rate (60, 75, 100, 120, 144, 165, 180 Hz) within 30–180 (lower rates are a symptom, not a target), with a live readout and a tooltip; display links only run at divisors of the refresh rate, so other values fall to the next lower one (90 on 120 Hz runs at 60). Below 120, animation time advances in whole refresh intervals and frames present at even spacing (`present(afterMinimumDuration:)`).