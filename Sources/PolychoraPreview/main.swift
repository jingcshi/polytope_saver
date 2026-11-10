import AppKit
import ImageIO
import UniformTypeIdentifiers
import PolychoraRender
import PolytopeKit

// Development harness: windowed preview with shader hot-reload, or a headless snapshot.
//
//   PolychoraPreview
//   PolychoraPreview --snapshot out.png [--kind 120] [--stereo 1] [--time 12] [--theme Ink] [--size 1600x1000] [--overlay quadrants|compact]
//                    [--approach 0…1] [--yaw degrees] [--fade 0…1 transition progress]
//                    [--surfaces cells|none] [--frame signature] [--disco] [--intensity x] [--opacity x] [--detail 0|1|2]

let shaderURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Shaders/Polychora.metal")
let loadShader = { try String(contentsOf: shaderURL, encoding: .utf8) }

let kindNames: [String: PolytopeKind] = ["5": .cell5, "8": .cell8, "16": .cell16, "24": .cell24, "120": .cell120, "600": .cell600]

func argument(_ name: String) -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
}

/// --exp insetCells,…: experiment switches by name (PolychoraSettings.Experiments.keys).
func applyExperiments(_ renderer: Renderer) {
    for name in (argument("--exp") ?? "").split(separator: ",") {
        if let i = PolychoraSettings.Experiments.keys.firstIndex(of: String(name)) {
            renderer.experiments[keyPath: PolychoraSettings.Experiments.paths[i]] = true
        }
    }
}

// GPU time per frame by mode, at a drawable size (default: the built-in display) with 4× MSAA.
//   PolychoraPreview --bench [--size 3456x2234] [--frames 240] [--samples 4]
if CommandLine.arguments.contains("--bench") {
    let dims = (argument("--size") ?? "3456x2234").split(separator: "x").compactMap { Int($0) }
    let frames = Int(argument("--frames") ?? "240") ?? 240
    let samples = Int(argument("--samples") ?? "4") ?? 4
    let renderer = try Renderer(device: MTLCreateSystemDefaultDevice()!, sampleCount: samples, shaderSource: loadShader)
    applyExperiments(renderer)
    if let k = argument("--inset").flatMap(Float.init) { renderer.cellInset = k }
    print("kind  proj    surfaces  median ms  p90 ms")
    for kind in [PolytopeKind.cell120, .cell600] {
        for stereo in [0.0, 1.0] {
            for surfaces in PolychoraSettings.Surfaces.allCases {
                var settings = PolychoraSettings()
                settings.polytope = kind
                renderer.surfaces = surfaces
                let show = Slideshow(settings: settings, randomStart: false)
                show.seek(timeline: 10, rotation: 0)
                show.overrideStereo(stereo)
                let t = renderer.gpuTimes(show, width: dims[0], height: dims[1], frames: frames).dropFirst(10).sorted()
                let row = String(format: "%-5@ %-7@ %-9@ %9.2f %7.2f", "\(kind.info.name.prefix(5))" as NSString,
                                 (stereo > 0 ? "stereo" : "persp") as NSString, surfaces.label as NSString,
                                 t[t.count / 2], t[t.count * 9 / 10])
                print(row)
            }
        }
    }
    exit(0)
}

// The options sheet, rendered to a PNG for layout checks.
//   PolychoraPreview --sheet out.png [--tab 0…3] [--tree]
if let out = argument("--sheet") {
    ConfigureSheet.showsPolytopeTree = CommandLine.arguments.contains("--tree")
    let sheet = ConfigureSheet(settings: PolychoraSettings()) { _ in }
    sheet.select(tab: Int(argument("--tab") ?? "0") ?? 0)
    let v = sheet.window.contentView!
    v.layoutSubtreeIfNeeded()
    // --squash: System Settings briefly lays the sheet out shorter while presenting it.
    if CommandLine.arguments.contains("--squash") {
        let full = v.frame.size
        v.setFrameSize(NSSize(width: full.width, height: full.height - 55))
        v.layoutSubtreeIfNeeded()
        v.setFrameSize(full)
        v.layoutSubtreeIfNeeded()
    }
    if CommandLine.arguments.contains("--frames") {
        print("root \(v.frame) window content \(sheet.window.contentView!.frame)")
        for s in v.subviews { print("  \(type(of: s)) \(s.frame) ambiguous=\(s.hasAmbiguousLayout)") }
    }
    let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
    v.cacheDisplay(in: v.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    exit(0)
}

if let out = argument("--snapshot") {
    var settings = PolychoraSettings()
    settings.polytope = kindNames[argument("--kind") ?? "120"] ?? .cell120
    settings.theme = argument("--theme") ?? Theme.ink.name
    let dims = (argument("--size") ?? "1600x1000").split(separator: "x").compactMap { Int($0) }
    let time = Double(argument("--time") ?? "5") ?? 5

    let device = MTLCreateSystemDefaultDevice()!
    let renderer = try Renderer(device: device, sampleCount: 4, shaderSource: loadShader)
    renderer.theme = Theme.named(settings.theme)
    if argument("--coloring") == "rings" { renderer.coloring = .rings }
    switch argument("--surfaces") {
    case "cells": renderer.surfaces = .cells
    case "none": renderer.surfaces = .none
    default: break
    }
    if argument("--frame") == "signature" { renderer.frameColored = true }
    renderer.disco = CommandLine.arguments.contains("--disco")
    if argument("--cell-material") == "resin" { renderer.cellMaterial = .resin }
    applyExperiments(renderer)
    if let k = argument("--inset").flatMap(Float.init) { renderer.cellInset = k }
    renderer.surfaceAdjust = .init(intensity: Double(argument("--intensity") ?? "1") ?? 1,
                                   opacity: Double(argument("--opacity") ?? "1") ?? 1)
    if let d = argument("--detail").flatMap(Int.init).flatMap(PolychoraSettings.Detail.init) { renderer.detail = d }
    let show = Slideshow(settings: settings, randomStart: false)
    show.seek(timeline: 10, rotation: time)
    // --highlight seconds on the ring-highlight clock (6 s per ring; the hand-over is the last 2 s).
    if let h = argument("--highlight").flatMap(Double.init) { show.seek(timeline: 10, rotation: time, highlight: h) }
    show.overrideStereo(Double(argument("--stereo") ?? "0") ?? 0)
    show.overrideCamera(approach: Double(argument("--approach") ?? "0") ?? 0,
                        yaw: (Double(argument("--yaw") ?? "0") ?? 0) * .pi / 180)

    var frame = show.frame()
    if let f = argument("--fade").flatMap(Double.init) { frame.fade = f }
    var snapshot = renderer.snapshot(frame, width: dims[0], height: dims[1])
    if let layout = argument("--overlay"), let shot = snapshot {
        settings.overlayLayout = layout == "compact" ? .compact : .quadrants
        settings.showFPS = CommandLine.arguments.contains("--fps")
        snapshot = renderer.compositeOverlay(frame, settings: settings, onto: shot)
    }
    guard let image = snapshot,
          let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("snapshot failed") }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var view: PolychoraView!
    var shaderDate: Date?

    func applicationDidFinishLaunching(_ note: Notification) {
        let defaults = UserDefaults.standard
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        view = PolychoraView(frame: frame, settings: .load(from: defaults), isPreview: false, shaderSource: loadShader)
        window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.title = "Polychora preview"
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        shaderDate = modificationDate()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.checkShader() }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            self?.handle(e) == true ? nil : e
        }
        printHelp()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    private func modificationDate() -> Date? {
        try? FileManager.default.attributesOfItem(atPath: shaderURL.path)[.modificationDate] as? Date
    }

    private func checkShader() {
        let d = modificationDate()
        guard d != shaderDate else { return }
        shaderDate = d
        reload()
    }

    private func reload() {
        do { try view.renderer.reloadShaders(); print("shaders reloaded") }
        catch { print("shader error:\n\(error)") }
    }

    private func update(_ change: (inout PolychoraSettings) -> Void) {
        var s = view.settings
        change(&s)
        view.settings = s
        s.save(to: .standard)
        print("polytope=\(s.polytope.map { "\($0)" } ?? "all") projection=\(s.projection.label) theme=\(s.theme) speed=\(s.speed) layout=\(s.overlayLayout.label) fly=\(s.flyThrough.label)")
    }

    private func handle(_ e: NSEvent) -> Bool {
        switch e.keyCode {
        case 124: view.slideshow.skip(1); return true
        case 123: view.slideshow.skip(-1); return true
        default: break
        }
        guard let ch = e.charactersIgnoringModifiers?.lowercased() else { return false }
        let kinds = PolytopeKind.allCases
        switch ch {
        case "1", "2", "3", "4", "5", "6": update { $0.polytope = kinds[Int(ch)! - 1] }
        case "0": update { $0.polytope = nil }
        case "p": update { $0.projection = .init(rawValue: ($0.projection.rawValue + 1) % 3)! }
        case "t":
            update { s in
                let names = Theme.all.map(\.name)
                s.theme = names[((names.firstIndex(of: s.theme) ?? 0) + 1) % names.count]
            }
        case "i": update { $0.showInfo.toggle() }
        case "v": update { $0.flyThrough = .init(rawValue: ($0.flyThrough.rawValue + 1) % 3)! }
        case "l": update { $0.overlayLayout = .init(rawValue: ($0.overlayLayout.rawValue + 1) % 2)! }
        case "c": update { $0.showClock.toggle() }
        case "g": update { $0.showFPS.toggle() }
        case "s":
            update { s in
                let all = PolychoraSettings.Surfaces.allCases
                s.surfaces = all[((all.firstIndex(of: s.surfaces) ?? 0) + 1) % all.count]
            }
        case "m": update { $0.frameColored.toggle() }
        case "d": update { $0.disco.toggle() }
        case "=", "+": update { $0.speed = min($0.speed * 1.25, 8) }
        case "-": update { $0.speed = max($0.speed / 1.25, 0.1) }
        case " ": view.paused.toggle()
        case "r": reload()
        case "f": window.toggleFullScreen(nil)
        case "h": printHelp()
        default: return false
        }
        return true
    }

    private func printHelp() {
        print("""
        keys: ←/→ prev/next · 1-6 pick polytope · 0 cycle all · p projection mode · t theme
              i info · l info layout · v fly-through · c clock · g frame rate · s surfaces · m frame colours · d disco · +/- speed · space pause · r reload shaders · f fullscreen · h help
        shader: \(shaderURL.path) (auto-reloads on save)
        """)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
