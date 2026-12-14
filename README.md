# Polychora

A macOS screensaver of the six convex regular 4-polytopes: 5-, 8-, 16-, 24-, 120- and 600-cell.
Swift + Metal, ExtensionKit `.appex` screensaver (legacy `.saver` as fallback), built without an Xcode project.

![120-cell, stereographic](Resources/thumbnail@2x.png)

## Install

Prebuilt for Apple Silicon: download the zip from the latest GitHub release and follow [INSTALL.md](INSTALL.md).

## Build from source

```sh
make test        # geometry, rings, settings, timeline and offscreen Metal tests
make preview     # windowed dev harness, shader hot-reload
make install     # build Polychora.app (+ .appex) → /Applications, register with pluginkit (needs admin)
make install-legacy  # fallback: Polychora.saver → ~/Library/Screen Savers
make uninstall
make release     # tests, then build/Polychora-<version>.zip (arm64, ad-hoc signed) and its SHA-256
```

Then pick **Polychora** in System Settings → Wallpaper → Screen Saver → Other. *Options…* opens the configure sheet.

Requires Xcode (the Makefile sets `DEVELOPER_DIR`, so `xcode-select` can stay on the CLT) and the Metal Toolchain component.
The rendering tests compile the shader and compare related frames. They skip when no Apple GPU is available. Run `make test`, the preview and snapshots with GPU access to exercise the rendering path.

## Preview and tuning

Run `make preview` from this checkout to rebuild the standalone preview after Swift changes. It loads `Shaders/Polychora.metal` from source and reloads on save. The installed saver uses a bundled library.

- `s` surfaces · `a` acrylic/resin · `x` inset cells · `p` projection · `t` theme · `m` frame colours · `d` Disco
- `←/→` previous/next · `1–6` pick polytope · `0` cycle all · `v` fly-through · `+/-` rotation speed · `space` pause
- `i` info · `l` info layout · `c` clock · `g` frame rate · `f` fullscreen · `r` reload shaders · `h` help and current settings

For a repeatable comparison, keep rotation and ring time fixed and change one parameter:

```sh
p=.build/release/PolychoraPreview
$p --snapshot out.png --surfaces cells --cell-material resin --kind 120 --stereo 1 --time 20 --highlight 1 --theme Ink --inset 0.92
$p --snapshot fly.png --surfaces cells --cell-material resin --timeline 937 --overlay compact
$p --bench --cell-material resin --kind 600 --size 3456x2234 --frames 120
```

`--stereo` runs from 0 (perspective) to 1 (stereographic). `--time` sets rotation seconds; `--highlight` sets ring and Disco seconds. `--timeline` replays the slideshow at 60 Hz from the first polytope, or repeats just `--kind` if specified. The other clocks can still be overridden. Snapshots and benchmarks share `--kind`, `--size`, `--theme`, `--detail 0|1|2`, `--intensity`, `--opacity`, `--cell-material` and `--inset` (1 = exact). Benchmarks measure GPU time for all surfaces in both projections, excluding ten warm-up frames.

**Resin controls.** Find `kResinAbsorption` in `Shaders/Polychora.metal`. Each `float2` is **(perspective crystal, stereographic candy)**, blended during the morph. Start with `kResinFill` for haze, `kResinAbsorption` for depth of colour and `kResinFacet` for contrast between facets. `kResinReturn` and `kResinRim` light the interior; `kResinGloss` controls white highlights. `kResinEdge`, `kResinEdgeWidth` and `kResinEdgeTint` control the edge accents. For theme-specific changes, edit `Theme.Resin` (`scatter`, `filter`, `edgeLight`, `edgeDark`) and the cell palette in `Sources/PolychoraRender/Theme.swift`, then rebuild.

**Colour tuning.** Signature colours, Disco and the sheet's cell swatches share `Theme.paletteColor` in `Sources/PolychoraRender/Theme.swift`. `greenCyanBoost` adds up to 14% chroma around green and cyan; set it to zero to use the unadjusted palette. When a colour exceeds Display P3, `oklch` reduces chroma at fixed lightness and hue. Fixed theme colours are authored in linear sRGB and converted to linear P3 for rendering.

The preview and saver use Display P3 in SDR and extended-linear Display P3 in EDR. macOS converts the tagged output to the active profile of each display. PNG snapshots carry a Display P3 profile, including when composited with the overlay. Open them in a colour-managed viewer such as Preview.

## Layout

| Path | Role |
| --- | --- |
| `Sources/PolytopeKit` | Geometry: vertex sets, edges/faces/cells, Hopf-aligned rotations, ring orbits |
| `Sources/PolychoraRender` | Metal renderer, slideshow timeline, themes, settings, overlay; `PolychoraView` is host-agnostic |
| `Shaders/Polychora.metal` | All shaders; runtime-compiled in the preview, precompiled `.metallib` in the saver |
| `Sources/PolychoraAppex`, `Sources/PolychoraHost` | ExtensionKit screensaver and its containing app |
| `Sources/PolychoraSaver` | Legacy `ScreenSaverView` wrapper around `PolychoraView` |
| `Sources/PolychoraPreview` | Dev app and snapshot tool |
| `Resources/` | Saver `Info.plist`, thumbnails (`make thumbnail`) |

## Design

**Geometry.** Vertex coordinates are written out only for the 5-cell (as a regular pentagon-pair on the Clifford torus), 16-cell (±eᵢ), 8-cell ((±½)⁴), 24-cell (binary tetrahedral group 2T) and 600-cell (binary icosahedral group 2I). The 120-cell's vertices are the 600-cell's normalised cell centres. Cells are 4-cliques (simplicial cases) or the vertices maximising ⟨v, d⟩ for each dual direction d. Faces are ≥3-vertex intersections of adjacent cells.

**Projection.** One formula covers both modes: `p₃ = s.xyz · d / (d − s.w)`, where `s = mix(q, q/|q|, blend)`. With blend 0 and d = 2.2 this is the classic perspective projection of the flat polytope. With blend 1 and d = 1 it is stereographic projection of the polytope pushed onto S³: edges become circular arcs and cells become curved bubbles. Animating (d, blend) morphs one into the other. The scale factor λ = d/(d − w) also sets tube radius (conformal), capped near the pole. Geometry with large λ fades into fog.

**Motion.** Each polytope rotates by its *natural* one-parameter group: left multiplication by exp(θu) for a quaternion axis u through a vertex of 2T/2I/Q₈ (an isoclinic rotation whose orbits are Hopf circles), or the (θ, 2θ) Petrie double rotation for the 5-cell. One period maps the polytope onto itself, so rings of edges slide along themselves. Edges whose endpoints share an orbit are coloured by ring, which makes the Hopf great circles visible. A slow drift in four planes varies the view.

**Fly-through.** After each view's rotation phase (optionally only for the 120- and 600-cell), the rotation eases to a stop. The camera then travels to the projection centre, pans 360° about the vertical axis, and withdraws along the same path. Every move uses an eased trapezoidal velocity profile: accelerate, cruise, decelerate to rest. Rotation spins back up in the next phase. Five speed sliders (¼×–4×, log-scaled):
- *Animation speed* scales the still-camera phases: rotation hold (60 s), fades and morph.
- *Pan speed* scales the 360° pan (36 s).
- *Motion speed* scales the camera's approach and withdraw (9 s each).
- *Rotation speed* sets ω. Spin-up and spin-down use an angular acceleration proportional to √ω, so they last 2 s × √(rotation speed).
- *Ring speed* scales the hold (4 s), leaving the hand-over at 2 s. If the hand-over cannot finish before a camera move, the current ring stays fully visible until rotation resumes.

**Rendering.** The background and steel frame render with optional MSAA (4× by default). Faces or cells render at 1× over the resolved frame using weighted blended order-independent transparency (McGuire & Bavoil 2013). Curved tubes and faces tessellate by edge length and detail level. Frames last a whole number of refreshes: a 30 fps target on a 144 Hz display gives 28.8 fps.

**Cells.** One ring is active at a time. Each cell draws its back faces immediately before its fronts, so other cells cannot displace its exit depths. Acrylic has a soft diffuse body. Clear resin filters the frame by optical thickness and uses the nearest exit normal to approximate an internal reflection without blurring or displacing the frame behind it. Inset cells shrink about their 4D centroids to separate adjacent solids (`PolychoraSettings.insetScale`, 0.92); the default keeps shared faces coincident.

**Options.** The sheet has four tabs: General, Colors, Tempo and Advanced. Polytopes sit in a taxonomy (`Taxonomy.swift`). Each node is hidden, view only, or view and fly-through, and inherits its parent's mode unless set; each node also takes an even share of its parent's hue range. Only the six convex regular polychora render so far, so the tree view stays hidden and the Fly-through popup writes presets into it. Per-theme *Color intensity* multiplies surface chroma; *Opacity* multiplies optical density, mapping α to 1 − (1 − α)^k so it never exceeds 1. *Disco palette* gives every face and cell its own hue, a golden angle apart, drifting while the polytope rotates.

**Hosting.** The default build is an ExtensionKit screensaver (`Polychora.appex`, extension point `com.apple.screensaver`), the format Apple's own savers use. It runs in its own sandboxed process. The base classes (`ScreenSaverExtension`, `ScreenSaverViewController`, `ScreenSaverConfigurationViewController`) are exported by ScreenSaver.framework but undeclared, so `Sources/ScreenSaverPrivate` declares them (after [AppexSaverMinimal](https://github.com/AerialScreensaver/AppexSaverMinimal)). The entry point is `NSExtensionMain`. `pkd` only accepts the appex when its host app sits in `/Applications` and is not marked launch-disabled, so `make install` launches the host once (with `--register-only`). Launching `Polychora.app` normally makes Polychora the screensaver on every display and space through [PaperSaver](https://github.com/AerialScreensaver/PaperSaver), which rewrites the wallpaper store, restarts WallpaperAgent and rolls back if verification fails. System Settings lists third-party extensions under "Other" with no way to add a category. The options sheet closes through the private `configureSheetDidEnd`, as Apple's savers do.

The legacy `.saver` works around `legacyScreenSaver` bugs. Rendering runs from the MTKView's own display link rather than `animateOneFrame`. Shaders load from the saver's bundle, not the host's. The process exits 1 s after `com.apple.screensaver.willstop`, because the host otherwise piles up instances.

## Background

XScreenSaver's `Polytopes` (2003) covers the same six objects. Polychora uses the private `.appex` API by default to avoid the legacy host's multi-display sizing bugs.
