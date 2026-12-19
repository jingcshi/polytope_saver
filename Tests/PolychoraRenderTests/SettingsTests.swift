import Foundation
import Testing
@testable import PolychoraRender
import PolytopeKit

@Suite struct SettingsTests {
    @Test func targetFPSStepsAreRefreshDivisors() {
        let steps = PolychoraSettings.targetFPSSteps
        #expect(steps == [30, 33, 36, 40, 45, 48, 50, 55, 60, 72, 75, 90, 100, 120, 144, 165, 180])
        #expect(steps[steps.count / 2] == 60)
    }

    @Test func effectiveFPSUsesWholeRefreshIntervals() {
        #expect(PolychoraSettings.effectiveFPS(target: 120, refresh: 120) == 120)
        #expect(PolychoraSettings.effectiveFPS(target: 90, refresh: 120) == 60)
        #expect(PolychoraSettings.effectiveFPS(target: 180, refresh: 60) == 60)
        #expect(PolychoraSettings.effectiveFPS(target: 60, refresh: 165) == 55)
        #expect(PolychoraSettings.effectiveFPS(target: 24, refresh: 120) == 24)
        #expect(PolychoraSettings.effectiveFPS(target: 25, refresh: 60) == 20)
    }

    @Test func effectiveFPSKeepsFractionalRates() {
        let fps = PolychoraSettings.effectiveFPS(target: 30, refresh: 144)
        #expect(fps == 28.8)
        #expect(1 / fps == 5.0 / 144)
        #expect(PolychoraSettings.effectiveFPS(target: 60, refresh: 75) == 37.5)
    }

    private func scratchDefaults() -> UserDefaults {
        let name = "PolychoraTests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func defaultsMatchVersion1() {
        let s = PolychoraSettings()
        #expect(s.flyThrough == .large)
        #expect(s.shownKinds == PolytopeKind.allCases)
        #expect(s.hue(of: .cell5) == 29 && s.hue(of: .cell600) == 145)
        #expect(s.adjust(for: "Sky") == .init())
        #expect(s.msaa == 4 && s.hdr && s.detail == .medium && !s.disco && !s.frameColored)
    }

    @Test func modesInheritAndFamiliesOverride() {
        var s = PolychoraSettings()
        #expect(s.mode(of: .cell120) == .flyThrough)
        #expect(s.mode(of: .cell8) == .view)
        s.setMode(.hide, for: "convex-regular")
        #expect(s.shownKinds == [.rectifiedTesseract, .truncatedTesseract, .rectified24, .grandAntiprism])
        s.setMode(.hide, for: "convex-uniform")
        #expect(PolytopeKind.allCases.allSatisfy { s.mode(of: $0) == .hide })
        #expect(s.shownKinds == PolytopeKind.allCases)    // all hidden falls back to all
        s.setMode(.flyThrough, for: Taxonomy.id(of: .cell8))
        #expect(s.shownKinds == [.cell8])
        #expect(s.flyThrough == .large)
        s.flyThrough = .all
        #expect(PolytopeKind.allCases.allSatisfy { s.mode(of: $0) == .flyThrough })
        s.flyThrough = .off
        #expect(s.polytopeModes == [Taxonomy.root.id: .view])
    }

    @Test func shippedTreeContainsEveryKindOnce() {
        let nodes = Taxonomy.shippedNodes
        #expect(nodes.compactMap(\.kind) == PolytopeKind.allCases)
        #expect(nodes.filter(\.isLeaf).map(\.id) == [
            "cell5", "cell8", "cell16", "cell24", "cell120", "cell600",
            "rectified-tesseract", "truncated-tesseract", "rectified-24-cell", "grand-antiprism",
        ])
        #expect(nodes.filter { !$0.isLeaf }.map(\.id) == [
            "polychora", "convex-regular", "convex-uniform", "family-8-16", "family-24", "special",
        ])
    }

    @Test func familyRangesDivideAmongShippedChildrenAndRespectOverrides() {
        var s = PolychoraSettings()
        #expect(PolytopeKind.allCases.prefix(6).map { s.hue(of: $0) } == [29, 264, 100, 330, 200, 145])
        s.hueRanges["convex-uniform"] = 0...300
        #expect(s.hue(of: .rectifiedTesseract) == 25)
        #expect(s.hue(of: .truncatedTesseract) == 75)
        #expect(s.hue(of: .rectified24) == 150)
        #expect(s.hue(of: .grandAntiprism) == 250)
        s.hueRanges["family-8-16"] = 200...240
        s.hues["rectified-tesseract"] = 42
        #expect(s.hue(of: .rectifiedTesseract) == 42)
        #expect(s.hue(of: .truncatedTesseract) == 230)
        s.hueRanges["convex-regular"] = 0...60
        #expect(s.hue(of: .cell5) == 5)
        s.restoreGeneral()
        #expect(s.hue(of: .cell5) == 5)
        s.restoreColors()
        #expect(s.hueRanges.isEmpty && s.hues.isEmpty)
        #expect(s.hue(of: .cell5) == 29)
    }

    @Test func storedLeafOverridesSurviveFamilyEdits() {
        let d = scratchDefaults()
        d.set(["cell8": 17.5], forKey: "hues")
        d.set(["convex-regular": [0, 120], "family-24": [350, 1], "special": [0, 365],
               "missing": [10, 50], "cell5": [3, 4]], forKey: "hueRanges")
        var s = PolychoraSettings.load(from: d)
        #expect(s.hueRanges == ["convex-regular": 0...120])
        s.hueRanges["convex-regular"] = 100...220
        s.save(to: d)
        let t = PolychoraSettings.load(from: d)
        #expect(t.hueRanges == s.hueRanges)
        #expect(t.hue(of: .cell8) == 17.5)
        #expect(t.hue(of: .cell5) == 110)
    }

    @Test func hueRangesPartitionTheWheel() {
        #expect(Taxonomy.hueRange(of: Taxonomy.root.id) == 0...360)
        #expect(Taxonomy.hueRange(of: "star-regular") == 120...240)
        let family = Taxonomy.node("family-5")!
        let hues = family.children.map { Taxonomy.defaultHue(of: $0.id) }
        let r = Taxonomy.hueRange(of: "family-5")!
        #expect(hues == hues.sorted() && hues.allSatisfy { r.contains($0) })
        #expect(Taxonomy.defaultHue(of: Taxonomy.id(of: .cell8)) == 264)
        #expect(Taxonomy.descendants(of: "convex-uniform").count == 5 + 41)
    }

    @Test func roundTripsThroughDefaults() {
        var s = PolychoraSettings()
        s.theme = "Sky"
        s.setMode(.hide, for: Taxonomy.id(of: .cell16))
        s.hues[Taxonomy.id(of: .cell5)] = 10
        s.disco = true
        s.frameColored = true
        s.surfaceAdjust["Sky"] = .init(intensity: 2, opacity: 0.5)
        (s.msaa, s.hdr, s.detail, s.targetFPS) = (2, false, .high, 120)
        let d = scratchDefaults()
        s.save(to: d)
        let t = PolychoraSettings.load(from: d)
        #expect(t.theme == "Sky" && t.mode(of: .cell16) == .hide && t.mode(of: .cell120) == .flyThrough)
        #expect(t.hue(of: .cell5) == 10 && t.disco && t.frameColored)
        #expect(t.adjust(for: "Sky") == .init(intensity: 2, opacity: 0.5))
        #expect(t.msaa == 2 && !t.hdr && t.detail == .high && t.targetFPS == 120)
    }

    @Test func savedMaterialIdentifiersKeepTheirMeaning() {
        let d = scratchDefaults()
        for (id, label) in [(0, "Gel"), (1, "Crystal")] {
            d.set(id, forKey: "cellMaterial")
            #expect(PolychoraSettings.load(from: d).cellMaterial.label == label)
        }
    }

    @Test func insetMigratesAndResetsWithGeneral() {
        let d = scratchDefaults()
        d.set(["insetCells": true], forKey: "experiments")
        var s = PolychoraSettings.load(from: d)
        #expect(s.cellMaterial == .crystal)
        s.ringSpeed = 2
        s.cellMaterial = .gel
        s.save(to: d)
        #expect(d.bool(forKey: "insetCells"))
        s = .load(from: d)
        #expect(s.cellMaterial == .gel)
        s.restoreGeneral()
        s.save(to: d)
        #expect(!d.bool(forKey: "insetCells"))
        #expect(s.cellMaterial == .crystal && s.ringSpeed == 2)
    }

    @Test func migratesVersion1Keys() {
        let d = scratchDefaults()
        d.set(PolychoraSettings.FlyThrough.all.rawValue, forKey: "flyThrough")
        d.set(1, forKey: "frameColors")
        let s = PolychoraSettings.load(from: d)
        #expect(s.flyThrough == .all && s.frameColored)
    }

    @Test func restoreResetsOnlyItsTab() {
        var s = PolychoraSettings()
        s.theme = "Brass"
        s.disco = true
        s.speed = 2
        s.msaa = 1
        s.restoreColors()
        #expect(!s.disco && s.theme == "Brass" && s.speed == 2 && s.msaa == 1)
        s.restoreAll()
        #expect(s.theme == Theme.ink.name && s.speed == 1 && s.msaa == 4)
    }
}
