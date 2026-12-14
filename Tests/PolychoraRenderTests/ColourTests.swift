import simd
import Testing
@testable import PolychoraRender

@Suite struct ColourTests {
    @Test func cyanBeyondSRGBSurvivesInP3() {
        // OKLCH(0.8, 0.16, 200°) has linear sRGB red = −0.0831. Clipping before
        // conversion, or just tagging the old components as P3, loses the cyan.
        let cyan = oklch(0.8, 0.16, 200)
        #expect(simd_distance(cyan, [0.057553, 0.682803, 0.770667]) < 0.0001)
        #expect(simd_distance(oklch(0.5, 0, 29), SIMD3(repeating: 0.125)) < 0.00001)
    }

    @Test func excessiveChromaStopsAtTheConstantHueBoundary() {
        // P3 intersections at L = 0.8: C = 0.18228 for cyan and 0.10934 for blue.
        #expect(simd_distance(oklch(0.8, 0.76, 200), [0, 0.70402, 0.81101]) < 0.001)
        #expect(simd_distance(oklch(0.8, 0.76, 264), [0.35572, 0.50283, 1]) < 0.001)
    }

    @Test func selectiveBoostLeavesOtherHuesAlone() {
        let t = Theme.brass
        for h: Float in [29, 100, 145, 200, 264, 330] {
            let base = oklch(t.cells.L, t.cells.C, h)
            let actual = t.cellColor(hue: h)
            let distance = simd_distance(SIMD3(actual.x, actual.y, actual.z), base)
            #expect(h == 145 || h == 200 ? distance > 0.01 : distance < 0.0001)
        }
    }
}
