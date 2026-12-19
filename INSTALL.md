# Installing Polychora

Polychora is a macOS screensaver of the six regular 4D polytopes.

## Requirements

- A Mac with Apple Silicon (M1 or later). Intel Macs are not supported.
- macOS 27. Versions 15 to 26 may work but are untested.
- An administrator account, to put the app in `/Applications`.

## Install

1. Download [Polychora-1.1.0.zip](https://github.com/jingcshi/polytope_saver/releases/download/v1.1.0/Polychora-1.1.0.zip) and double-click it to unzip.
2. Drag `Polychora.app` into the **Applications** folder. It must be there: macOS ignores third-party screensavers anywhere else.
3. Open `Polychora.app`. The app isn't notarised by Apple, so the first launch is blocked with a message that Apple could not verify it. Click **Done**, then:
   - Open **System Settings → Privacy & Security**, scroll down to **Security**, and click **Open Anyway** next to the note about Polychora.
   - Authenticate, then click **Open** in the confirmation that follows.

   Alternatively, in Terminal: `xattr -dr com.apple.quarantine /Applications/Polychora.app`, then open the app normally.
4. Opening the app makes Polychora the screensaver on every display and Space. No window appears. The desktop may flicker once while macOS reloads its wallpaper service.

To pick it by hand instead, choose **Polychora** under **System Settings → Wallpaper → Screen Saver → Other**.

**Upgrading:** quit System Settings, replace `Polychora.app` in Applications, and open it again. Opening it reloads macOS's wallpaper service, which otherwise keeps talking to the old version and shows a black screen.

## Options

In **System Settings → Wallpaper → Screen Saver**, select Polychora, then **Options…**.

Each of the four tabs has its own restore button. **General** can also restore all settings.

- **General:** choose projection, fly-through, theme, surfaces, info card and clock. With **Cells**, choose **Crystal** (default) for clear facets and glossy reflections or **Gel** for softly lit interiors and rounded highlights. **Inset cells** opens small gaps between neighbours. Leave it off for exact shared faces.
- **Colors:** change each polytope's hue, give each face or cell a drifting hue with **Disco palette**, or apply colours to the frame. **Color intensity** and **Opacity** are saved separately for each theme.
- **Tempo:** adjust animation (holds, fades and morph), pan, camera motion, rotation and ring speed. Ring speed changes the time spent on one ring, not the two-second hand-over.
- **Advanced:** choose frame antialiasing, surface detail, HDR (EDR) output and target frame rate. Enable **Show frame rate** to check performance.

**Using several displays:** Polychora uses Display P3 with HDR on or off. macOS converts the colours for each display using its active colour profile. A narrower-gamut monitor may show less saturated greens and cyans. HDR controls the brightness of highlights separately.

### Choosing a frame rate

The target defaults to 60 fps. For even motion, Polychora holds each frame for a whole number of display refreshes: a 90 fps target on a 120 Hz display runs at 60, and a 30 fps target on a 144 Hz display runs at 28.8. Higher rates draw more power. If **Faces** cannot sustain the desired rate, try **Cells** or **None**.

## Uninstall

Pick another screensaver in System Settings, then move `/Applications/Polychora.app` to the Bin.

## Troubleshooting

- **Polychora isn't listed under Other.** Check that the app is in `/Applications` itself, not a subfolder, and open it once. If it still doesn't appear, log out and back in.
- **Black screen after upgrading.** Open `Polychora.app` once more, or run `killall WallpaperAgent` in Terminal.
- **Stutter or a hot Mac.** Lower the target frame rate, or set Surfaces to Cells or None.
- **Checking the download.** `shasum -a 256 Polychora-1.1.0.zip` should match the checksum on the [release page](https://github.com/jingcshi/polytope_saver/releases/tag/v1.1.0).
