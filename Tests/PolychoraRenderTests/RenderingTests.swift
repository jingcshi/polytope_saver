import Foundation
import Metal
import PolytopeKit
import Testing
@testable import PolychoraRender

/// Exercise the actual Swift/Metal interface. Compare related frames, not machine-specific golden PNGs.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice()?.supportsFamily(.apple1) == true))
struct RenderingTests {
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

    @Test func resinCarriesColourWithoutDiffuseFill() throws {
        let r = try renderer()
        r.surfaces = .cells
        r.cellMaterial = .resin
        // Isolate internal reflections from the transmission filter, scattering and drawn outlines.
        r.theme.resin.scatter = 0
        r.theme.resin.filter = 0
        r.theme.resin.edgeLight = 0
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
