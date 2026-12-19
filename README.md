# Polychora

A macOS screensaver of four-dimensional polytopes. Watch them rotate in four dimensions, see straight edges bend into arcs as the projection changes, then fly inside for a 360° view.

[Download v1.1.0 for Apple Silicon](https://github.com/jingcshi/polytope_saver/releases/download/v1.1.0/Polychora-1.1.0.zip) · [Installation guide](INSTALL.md) · [Release notes](https://github.com/jingcshi/polytope_saver/releases/tag/v1.1.0)

![A ring of cyan Crystal cells in a stereographic projection of the 120-cell, against the dark Ink theme](Resources/thumbnail@2x.png)

*The 120-cell in Ink. Its 120 dodecahedral cells form twelve rings of ten. The screensaver highlights one ring at a time.*

## Install

Requires an **Apple Silicon Mac**. Tested on macOS 27; macOS 15–26 are untested.

Unzip the download, move `Polychora.app` to `/Applications`, then open it. The app is ad-hoc signed, not notarised. If macOS blocks the first launch, follow the [Open Anyway instructions](INSTALL.md#install). Opening the app selects Polychora on all displays and Spaces.

To change the look, go to **System Settings → Wallpaper → Screen Saver → Other → Polychora → Options…**.

## What to look for

The v1.1.0 download visits the 5-cell, 8-cell (tesseract), 16-cell, 24-cell, 120-cell and 600-cell. By default, each starts in perspective and morphs into stereographic projection. The camera flies through the 120- and 600-cell.

**In the development build**, four uniform polychora join the six classics. In Cells mode the rectified and truncated tesseracts reveal the tetrahedra at the old vertices, then show how a tetrahedron meets four neighbouring cells. On the rectified 24-cell, a cube meets six cuboctahedra. The grand antiprism shows its two linked rings separately, together and alongside the tetrahedra between them.

Under **General**, expand a family to choose Hide, View only or View and fly-through for its members. Setting a family replaces its descendants' modes. Hiding everything falls back to the full slideshow.

Under **Colors**, select a polytope and adjust **Base hue**. Faces between unlike cells and the second cell type use a +100° accent. On the grand antiprism the rings use the base hue and −100°, and the tetrahedra use +100°. Disco replaces these offsets with a moving palette.

The development build adds **Void**: a true-black background, cool steel and subdued reflections. **Crystal** (formerly Clear resin) is the default material for Cells. **Gel** replaces Acrylic and keeps its soft interior lighting through both projections.

**To get the look above**, choose **Stereographic**, **Ink** and **Surfaces → Cells** on the General tab. Set **Cells** to **Crystal** (Clear resin in v1.1.0), enable **Inset cells**, and choose **High** surface detail under Advanced. Turn off the info card and clock for an unobstructed view.

- **General:** choose Ink, Sky, Porcelain, Brass or Void. Show just the steel frame, add glass faces, or highlight groups of cells. Gel has a soft body and rounded highlights; Crystal changes from clear facets to glossy hard candy. The info card and clock are optional.
- **Colors:** give each polytope a signature hue, colour the frame, or let the Disco palette cycle through hues on individual faces and cells. Each theme remembers its own colour intensity and opacity.
- **Tempo:** adjust the slideshow, camera pan, camera travel, rotation and ring speed independently.
- **Advanced:** set antialiasing, surface detail and target frame rate. Display P3 colour works with HDR on or off; HDR allows brighter highlights on supported displays.

## Build from source

Polychora uses Swift, Metal and Swift Package Manager. You need Xcode with the Metal Toolchain component, but no Xcode project. The Makefile sets `DEVELOPER_DIR`, so `xcode-select` can stay on the Command Line Tools.

```sh
make preview     # run in a window without installing; shaders reload on save
make test        # geometry, rings, settings, timeline, colour and offscreen Metal tests
make app         # build and sign build/Polychora.app without installing
make install     # install in /Applications and register the extension (needs admin)
make install-legacy  # fallback: Polychora.saver → ~/Library/Screen Savers
make uninstall
make thumbnail   # regenerate the image above and both sizes of the System Settings thumbnail
make release     # tests, then build/Polychora-<version>.zip (arm64, ad-hoc signed) and its SHA-256
```

After `make install`, select Polychora in System Settings. The rendering tests compile the shader and compare related frames. They skip when no Apple GPU is available.

## Preview and tuning

Run `make preview` from this checkout to rebuild the standalone preview after Swift changes. It loads `Shaders/Polychora.metal` from source and reloads on save. The installed saver uses a bundled library.

- `s` surfaces · `a` Gel/Crystal · `x` inset cells · `p` projection · `t` theme · `m` frame colours · `d` Disco
- `←/→` previous/next · `1–6` classics · `7` rectified tesseract · `8` truncated tesseract · `9` rectified 24-cell · `b` grand antiprism · `0` slideshow · `v` fly-through presets · `+/-` rotation speed · `space` pause
- `i` info · `c` clock · `g` frame rate · `f` fullscreen · `r` reload shaders · `h` help and current settings

The first snapshot reproduces the README image. Keep `--time` and `--highlight` fixed to compare materials in the same pose.

The new `--kind` codes are `r8`, `t8`, `r24` and `ga`. In Cells mode try `--highlight 1`, `7` and `13` at the same `--time` to compare the opening three selections.

```sh
p=.build/release/PolychoraPreview
$p --snapshot out.png --kind 120 --stereo 1 --theme Ink --surfaces cells --cell-material crystal \
    --inset 0.92 --detail 2 --time 54 --highlight 67 --size 960x624
$p --snapshot fly.png --surfaces cells --cell-material gel --timeline 937 --overlay
$p --snapshot linked.png --kind ga --time 25 --highlight 13 --surfaces cells --cell-material crystal --inset 0.92 --overlay
$p --bench --cell-material crystal --kind 600 --size 3456x2234 --frames 120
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

**Motion.** Each polytope rotates by its *natural* one-parameter group: left multiplication by exp(θu) for a quaternion axis u through a vertex of 2T/2I/Q₈ (an isoclinic rotation whose orbits are Hopf circles), or the (θ, 2θ) Petrie double rotation for the 5-cell. One period maps the polytope onto itself. A slow drift in four planes varies the view.

**Fly-through.** After each view's rotation phase (optionally only for the 120- and 600-cell), the rotation eases to a stop. The camera then travels to the projection centre, pans 360° about the vertical axis, and withdraws along the same path. Every move uses an eased trapezoidal velocity profile: accelerate, cruise, decelerate to rest. Rotation spins back up in the next phase. Five speed sliders (¼×–4×, log-scaled):
- *Animation speed* scales the still-camera phases: rotation hold (60 s), fades and morph.
- *Pan speed* scales the 360° pan (36 s).
- *Motion speed* scales the camera's approach and withdraw (9 s each).
- *Rotation speed* sets ω. Spin-up and spin-down use an angular acceleration proportional to √ω, so they last 2 s × √(rotation speed).
- *Ring speed* scales the hold (4 s), leaving the hand-over at 2 s. If the hand-over cannot finish before a camera move, the current ring stays fully visible until rotation resumes.

**Rendering.** The background and steel frame render with optional MSAA (4× by default). Faces or cells render at 1× over the resolved frame using weighted blended order-independent transparency (McGuire & Bavoil 2013). Curved tubes and faces tessellate by edge length and detail level. Frames last a whole number of refreshes: a 30 fps target on a 144 Hz display gives 28.8 fps.

**Cells.** A ring is a cycle of cells in which each neighbour shares a whole face. The 5-cell highlights a single cell instead. Each cell draws its back faces immediately before its fronts, so other cells cannot displace its exit depths. Both materials filter the frame by optical thickness. Crystal uses the nearest exit normal to approximate internal reflection. Gel uses it to estimate light entering the far side, with brighter colour through thin regions and a broad reflection around a small glint. Inset cells shrink about their 4D centroids to separate adjacent solids (`PolychoraSettings.insetScale`, 0.92); the default keeps shared faces coincident.

**Palettes.** *Color intensity* multiplies surface chroma. *Opacity* scales optical density: for faces, α becomes 1 − (1 − α)^k; for cells it scales the optical path. *Disco palette* spaces hues a golden angle apart and advances them while the polytope rotates.

**Hosting.** The default build is an ExtensionKit screensaver (`Polychora.appex`, extension point `com.apple.screensaver`), the format Apple's own savers use. It runs in its own sandboxed process. The base classes (`ScreenSaverExtension`, `ScreenSaverViewController`, `ScreenSaverConfigurationViewController`) are exported by ScreenSaver.framework but undeclared, so `Sources/ScreenSaverPrivate` declares them (after [AppexSaverMinimal](https://github.com/AerialScreensaver/AppexSaverMinimal)). The entry point is `NSExtensionMain`. `pkd` only accepts the appex when its host app sits in `/Applications` and is not marked launch-disabled, so `make install` launches the host once (with `--register-only`). Launching `Polychora.app` normally makes Polychora the screensaver on every display and space through [PaperSaver](https://github.com/AerialScreensaver/PaperSaver), which rewrites the wallpaper store, restarts WallpaperAgent and rolls back if verification fails. System Settings lists third-party extensions under "Other" with no way to add a category. The options sheet closes through the private `configureSheetDidEnd`, as Apple's savers do.

The legacy `.saver` works around `legacyScreenSaver` bugs. Rendering runs from the MTKView's own display link rather than `animateOneFrame`. Shaders load from the saver's bundle, not the host's. The process exits 1 s after `com.apple.screensaver.willstop`, because the host otherwise piles up instances.

## Background

XScreenSaver's `Polytopes` (2003) covers the six convex regular polychora. Polychora uses the private `.appex` API by default to avoid the legacy host's multi-display sizing bugs.
