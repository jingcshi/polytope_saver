import CoreGraphics
import Foundation
import Metal
import PolytopeKit
import Testing
@testable import PolychoraRender

/// Exercise the actual Swift/Metal interface. Compare related frames, not machine-specific golden PNGs.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice()?.supportsFamily(.apple1) == true))
struct RenderingTests {
    @Test(arguments: [PolytopeKind.rectifiedTesseract, .truncatedTesseract, .rectified24, .grandAntiprism])
    func mixedPresentations(_ kind: PolytopeKind) throws {
        let r = try renderer()
        r.surfaces = .cells
        r.cellMaterial = .crystal
        let p = r.polytope(kind)
        let accents = Renderer.cellAccents(p)
        #expect(Set(accents).count == (kind == .grandAntiprism ? 3 : 2))
        var frame = Slideshow(settings: PolychoraSettings(), randomStart: false).frame()
        frame.kind = kind
        frame.fade = 1
        frame.stage = .view
        frame.focus = 1
        for stereo in [0.0, 1.0] {
            frame.stereo = stereo
            func render(_ index: Int) throws -> Data {
                frame.highlight = Double(index)
                let group = try #require(r.cardSelection(frame))
                let card = InfoCard(p, selection: group, slide: nil)
                #expect(card.note == p.selections[index].caption)
                let image = try #require(r.snapshot(frame, width: 256, height: 160))
                return try #require(image.dataProvider?.data) as Data
            }
            let first = try render(0), second = try render(1), mixed = try render(2)
            #expect(first != second && mixed != first && mixed != second)
        }
    }

    private func renderer() throws -> Renderer {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let device = try #require(MTLCreateSystemDefaultDevice())
        return try Renderer(device: device, sampleCount: 1) {
            try String(contentsOf: root.appendingPathComponent("Shaders/Polychora.metal"), encoding: .utf8)
        }
    }

    private func pixels(_ renderer: Renderer, _ kind: PolytopeKind, stereo: Double, time: Double) throws -> [UInt8] {
        var settings = PolychoraSettings()
        settings.polytope = kind
        let show = Slideshow(settings: settings, randomStart: false)
        show.seek(timeline: 10, rotation: time, highlight: 1)
        show.overrideStereo(stereo)
        let image = try #require(renderer.snapshot(show.frame(), width: 256, height: 160))
        let data = try #require(image.dataProvider?.data)
        return Array(data as Data)
    }

    @Test func voidHasTrueBlackBeyondTheFrame() throws {
        let r = try renderer()
        r.theme = Theme.named("Void")
        #expect(r.theme.name == "Void")
        func background(_ bytes: [UInt8]) -> [UInt8] {
            (0..<160).flatMap { y in
                let start = y * 256 * 4
                return (0..<(16 * 4)).compactMap { $0 % 4 == 3 ? nil : bytes[start + $0] }
            }
        }
        for mode in PolychoraSettings.Surfaces.allCases {
            r.surfaces = mode
            let image = try pixels(r, .cell8, stereo: 0, time: 12)
            #expect(background(image).allSatisfy { $0 == 0 })
            #expect(stride(from: 0, to: image.count, by: 4).contains { image[$0] > 50 })
        }
    }

    @Test @MainActor func snapshotsRetainDisplayP3WithAndWithoutOverlay() throws {
        let r = try renderer()
        let settings = PolychoraSettings()
        let frame = Slideshow(settings: settings, randomStart: false).frame()
        let image = try #require(r.snapshot(frame, width: 640, height: 400))
        let overlay = try #require(r.compositeOverlay(frame, settings: settings, onto: image))
        #expect(image.colorSpace?.name == CGColorSpace.displayP3)
        #expect(overlay.colorSpace?.name == CGColorSpace.displayP3)
    }

    @Test func switchingEDRKeepsP3Primaries() throws {
        let r = try renderer()
        r.surfaces = .cells
        r.disco = true
        let show = Slideshow(settings: PolychoraSettings(), randomStart: false)
        show.seek(timeline: 10, rotation: 5, highlight: 1)
        for hdr in [true, false] {
            try r.configure(sampleCount: 1, hdr: hdr)
            r.headroom = hdr ? 2 : 1
            #expect(r.colorSpace.name == (hdr ? CGColorSpace.extendedLinearDisplayP3 : CGColorSpace.displayP3))
            #expect(r.colorFormat == (hdr ? MTLPixelFormat.rgba16Float : .bgra8Unorm_srgb))
            #expect(r.gpuTimes(show, width: 256, height: 160, frames: 1).count == 1)
        }
    }

    @Test func overlappingLayersBeyondOneMaskWord() throws {
        let r = try renderer()
        r.surfaces = .cells
        var settings = PolychoraSettings()
        settings.polytope = .cell120
        let show = Slideshow(settings: settings, randomStart: false)
        show.seek(timeline: 10, rotation: 5)
        let ring = r.polytope(.cell120).selections[0].cells
        func render(_ index: Int) throws -> Data {
            var frame = show.frame()
            frame.highlight = Double(index)
            frame.focus = 1
            let image = try #require(r.snapshot(frame, width: 256, height: 160))
            return try #require(image.dataProvider?.data) as Data
        }
        let reference = try render(0)
        try r.setLayers((0..<32).map { [$0] } + [ring], for: .cell120)
        let single = try render(0), repeated = try render(32)
        #expect(single != reference)
        #expect(repeated == reference)
    }

    @Test func discoMatchesSignatureForOneCell() throws {
        // The first 5-cell selection contains only cell 0. Zero the drift for an exact colour match.
        let r = try renderer()
        r.surfaces = .cells
        r.hues[.cell5] = 200
        var settings = PolychoraSettings()
        settings.polytope = .cell5
        let show = Slideshow(settings: settings, randomStart: false)
        show.seek(timeline: 10, rotation: 5, highlight: 0)
        func render() throws -> Data {
            let image = try #require(r.snapshot(show.frame(), width: 256, height: 160))
            return try #require(image.dataProvider?.data) as Data
        }
        let plain = try render()
        r.disco = true
        let disco = try render()
        #expect(zip(plain, disco).allSatisfy { abs(Int($0) - Int($1)) <= 1 })
        r.hues[.cell5] = 29
        let red = try render()
        #expect(red != disco)
    }

    @Test(arguments: PolychoraSettings.CellMaterial.allCases)
    func thinCellsDoNotFlash(_ material: PolychoraSettings.CellMaterial) throws {
        let r = try renderer()
        r.surfaces = .cells
        r.cellMaterial = material
        // Hold the same ring while a cell's supporting hyperplane crosses the projection eye.
        for (kind, start) in [(PolytopeKind.cell16, 3.85), (.cell8, 8.92)] {
            var previous = try pixels(r, kind, stereo: 0, time: start)
            var peak = 0
            for i in 1...8 {
                let current = try pixels(r, kind, stereo: 0, time: start + Double(i) * 0.005)
                // Count abrupt changes in green (BGRA). Allow normal edge motion and raster noise.
                let jumps = stride(from: 1, to: current.count, by: 4).filter {
                    abs(Int(current[$0]) - Int(previous[$0])) > 35
                }.count
                peak = max(peak, jumps)
                previous = current
            }
            #expect(peak < 65, "\(kind): \(peak) jumping pixels")
        }
    }

    @Test func gelScattersLightAndFiltersTheBackground() throws {
        let r = try renderer()
        r.surfaces = .cells
        r.cellMaterial = .gel
        for stereo in [0.0, 0.5, 1.0] {
            for theme in [Theme.void, .porcelain] {
                r.theme = theme
                let full = try pixels(r, .cell8, stereo: stereo, time: 12)
                if theme.name == Theme.void.name {
                    r.theme.gel.scatter = 0
                } else {
                    r.theme.gel.filter = 0
                }
                let reduced = try pixels(r, .cell8, stereo: stereo, time: 12)
                let changed = zip(full, reduced).filter { abs(Int($0) - Int($1)) > 4 }.count
                #expect(changed > 100, "\(theme.name) at stereo \(stereo)")
            }
        }
    }

    @Test func crystalCarriesColourWithoutDiffuseFill() throws {
        let r = try renderer()
        r.surfaces = .cells
        r.cellMaterial = .crystal
        // Isolate internal reflections from the transmission filter, scattering and drawn outlines.
        r.theme.crystal.scatter = 0
        r.theme.crystal.filter = 0
        r.theme.crystal.edgeLight = 0
        for stereo in [0.0, 1.0] {
            r.hues[.cell8] = 29
            let red = try pixels(r, .cell8, stereo: stereo, time: 12)
            r.hues[.cell8] = 264
            let blue = try pixels(r, .cell8, stereo: stereo, time: 12)
            let changed = zip(red, blue).filter { abs(Int($0) - Int($1)) > 4 }.count
            #expect(changed > 100, "No coloured internal highlights at stereo \(stereo)")
        }
    }

    @Test func onlyCurvedTubesRespondToDetail() throws {
        let r = try renderer()
        r.surfaces = .none
        for stereo in [0.0, 0.5, 1.0] {
            r.detail = .low
            let low = try pixels(r, .cell5, stereo: stereo, time: 20)
            r.detail = .high
            let high = try pixels(r, .cell5, stereo: stereo, time: 20)
            let changed = zip(low, high).filter { $0 != $1 }.count
            #expect(stereo == 0 ? changed == 0 : changed > 20)
        }
    }
}
