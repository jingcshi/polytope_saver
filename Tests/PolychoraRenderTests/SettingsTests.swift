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

    @Test func insetMigratesAndResetsWithGeneral() {
        let d = scratchDefaults()
        d.set(["insetCells": true], forKey: "experiments")
        var s = PolychoraSettings.load(from: d)
        s.ringSpeed = 2
        s.cellMaterial = .resin
        s.save(to: d)
        #expect(d.bool(forKey: "insetCells"))
        s = .load(from: d)
        #expect(s.cellMaterial == .resin)
        s.restoreGeneral()
        s.save(to: d)
        #expect(!d.bool(forKey: "insetCells"))
        #expect(s.cellMaterial == .acrylic && s.ringSpeed == 2)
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
