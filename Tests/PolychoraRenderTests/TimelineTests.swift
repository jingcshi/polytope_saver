import Testing
@testable import PolychoraRender
import PolytopeKit

@Suite struct TimelineTests {
    @Test func newPresentationsBeginAtTheirFirstSelection() {
        var settings = PolychoraSettings()
        settings.flyThrough = .off
        let show = Slideshow(settings: settings, randomStart: false)
        show.seek(timeline: 6 * 128 - 0.01, rotation: 4)
        show.advance(by: 0.02)
        #expect(show.frame().kind == .rectifiedTesseract)
        #expect(show.frame().highlight < 0.01)
        for kind in [PolytopeKind.truncatedTesseract, .rectified24, .grandAntiprism] {
            show.advance(by: 12)
            show.skip(1)
            #expect(show.frame().kind == kind)
            #expect(show.frame().highlight < 1)
        }
    }

    @Test func uniformFamiliesKeepBothFlyThroughsAndDissolves() {
        var settings = PolychoraSettings()
        settings.setMode(.hide, for: "convex-regular")
        settings.setMode(.flyThrough, for: "convex-uniform")
        let show = Slideshow(settings: settings, randomStart: false)
        for (i, kind) in settings.shownKinds.enumerated() {
            let start = Double(i) * 240
            show.seek(timeline: start, rotation: 0)
            #expect(show.frame().kind == kind && show.frame().fade == 0)
            for (t, stereo) in [(90.0, 0.0), (210.0, 1.0)] {
                show.seek(timeline: start + t, rotation: t)
                let f = show.frame()
                #expect(f.kind == kind && f.stage == .flyThrough && f.stereo == stereo)
                #expect(f.approach == 1 && f.yaw > 0)
            }
            show.seek(timeline: start + 120, rotation: 0)
            #expect(show.frame().stage == .transition)
        }
    }

    @Test func travelIsMonotoneAndContinuous() {
        #expect(abs(travel(0)) < 1e-12)
        #expect(abs(travel(1) - 1) < 1e-12)
        var previous = 0.0
        for k in 1...1000 {
            let x = travel(Double(k) / 1000)
            #expect(x >= previous)
            #expect(x - previous < 0.002)
            previous = x
        }
    }

    /// The phase label advances on spin-down done, withdraw done, morph done and spin-down done again.
    @Test func phaseLabelFollowsStages() {
        var s = PolychoraSettings()
        s.polytope = .cell5
        s.projection = .alternate
        s.flyThrough = .all
        let show = Slideshow(settings: s, randomStart: false)
        // fade-in 1.5, hold 60, fly 2 + 9 + 36 + 9 (to 117.5), morph 5, hold 60 (to 182.5), fly (to 238.5), fade-out.
        let expected: [(Double, String)] = [
            (20, "perspective projection"), (62, "perspective projection"),
            (64, "perspective fly-through"), (117, "perspective fly-through"),
            (118, "perspective → stereographic"), (122, "perspective → stereographic"),
            (123, "stereographic projection"), (183, "stereographic projection"),
            (185, "stereographic fly-through"), (239, "stereographic fly-through"),
        ]
        for (t, label) in expected {
            show.seek(timeline: t, rotation: 0)
            #expect(show.frame().phaseLabel == label, "t = \(t)")
        }
    }

    /// The frame un-dims over the spin-down into a fly-through, stays lit through it, and re-dims over the morph.
    @Test func focusReleasesForFlyThrough() {
        var s = PolychoraSettings()
        s.polytope = .cell5
        s.projection = .alternate
        s.flyThrough = .all
        let show = Slideshow(settings: s, randomStart: false)
        let expected: [(Double, Double)] = [(20, 1), (61.5, 1), (62.5, 0.5), (63.5, 0), (100, 0),
                                            (117.5, 0), (120, 0.5), (122.5, 1), (150, 1)]
        for (t, focus) in expected {
            show.seek(timeline: t, rotation: 0)
            #expect(abs(show.frame().focus - focus) < 1e-9, "t = \(t)")
        }
    }

    /// Ring speed scales only the time before the fixed 2 s hand-over.
    @Test func ringSpeedKeepsHandoverLength() {
        for (speed, slot) in [(1.0, 6.0), (2.0, 4.0), (0.5, 10.0)] {
            #expect(abs(Slideshow.highlightSeconds(ringSpeed: speed) - slot) < 1e-12)
            #expect(abs((1 - Slideshow.handoverStart(ringSpeed: speed)) * slot - 2) < 1e-12)
        }
    }

    @Test func flyThroughNeverFreezesBetweenRings() {
        // The old clock stopped at 41 s: exactly halfway through the 40…42 s hand-over.
        for (animation, rotation, ring) in [(1.5, 1.0, 1.0), (0.5, 0.25, 2.0), (1.5, 4.0, 4.0)] {
            var s = PolychoraSettings()
            s.polytope = .cell120
            s.surfaces = .cells
            s.animationSpeed = animation
            s.speed = rotation
            s.ringSpeed = ring
            let show = Slideshow(settings: s, randomStart: false)
            let stop = 61.5 / animation + 2 * rotation.squareRoot()
            for _ in 0..<Int((stop * 60).rounded(.up)) + 1 { show.advance(by: 1.0 / 60) }
            let f = show.frame()
            #expect(f.stage == .flyThrough)
            #expect(f.highlight.truncatingRemainder(dividingBy: 1) <= f.highlightHandoverStart + 1e-8)
            show.advance(by: 53)
            #expect(show.frame().highlight == f.highlight)
        }
    }

    @Test func defaultCycleHoldsOneRingDuringEveryCameraMove() {
        var s = PolychoraSettings()
        s.surfaces = .cells
        let show = Slideshow(settings: s, randomStart: false)
        var stops = 0
        var held: Double?
        for tick in 0..<(992 * 60) {
            if tick % 60 == 0 {
                let f = show.frame()
                if f.stage == .flyThrough {
                    if let held {
                        #expect(f.highlight == held)
                    } else {
                        #expect(f.highlight.truncatingRemainder(dividingBy: 1) <= f.highlightHandoverStart + 1e-8)
                        held = f.highlight
                        stops += 1
                    }
                } else {
                    held = nil
                }
            }
            show.advance(by: 1.0 / 60)
        }
        #expect(stops == 4)
    }

    /// Rotation and the cell highlight clock stop for the whole camera move; the camera returns to rest.
    @Test func flyThroughFreezesRotation() {
        var s = PolychoraSettings()
        s.polytope = .cell120
        s.projection = .perspective
        s.flyThrough = .large
        var fast = s
        fast.speed = 2    // the highlight clock ignores the rotation dial
        let spun = Slideshow(settings: fast, randomStart: false)
        spun.seek(timeline: 10, rotation: 0)
        spun.advance(by: 1)
        #expect(abs(spun.highlightTime - 11) < 1e-9)

        let show = Slideshow(settings: s, randomStart: false)
        // fade-in 1.5 + hold 60 + spin-down 2 → approach starts at 63.5 s; fly-through ends at 63.5 + 9 + 36 + 9 = 117.5 s.
        show.seek(timeline: 63.6, rotation: 0, highlight: 0)
        let r0 = show.rotationTime
        var maxApproach = 0.0, maxYaw = 0.0
        for _ in 0..<(538 * 6) {
            show.advance(by: 1.0 / 60)
            let f = show.frame()
            maxApproach = max(maxApproach, f.approach)
            maxYaw = max(maxYaw, f.yaw)
        }
        #expect(show.rotationTime == r0)
        #expect(show.highlightTime == 0)
        #expect(abs(maxApproach - 1) < 1e-9)
        #expect(abs(maxYaw - 2 * .pi) < 1e-3)
        show.advance(by: 1)
        #expect(show.frame().approach == 0)
        show.advance(by: 1)
        #expect(show.rotationTime > r0)
    }

    /// Motion speed stretches only approach/withdraw, pan speed the panorama, animation speed the hold,
    /// rotation speed the spin-down (∝ √speed).
    @Test func speedDialsScaleTheirOwnPhases() {
        func approachWindow(animation: Double = 1, pan: Double = 1, motion: Double = 1,
                            rotation: Double = 1) -> (start: Double, end: Double) {
            var s = PolychoraSettings()
            s.polytope = .cell600
            s.projection = .perspective
            s.animationSpeed = animation
            s.panSpeed = pan
            s.motionSpeed = motion
            s.speed = rotation
            let show = Slideshow(settings: s, randomStart: false)
            var start = Double.nan, end = Double.nan
            for k in 0..<20000 {
                let t = Double(k) * 0.01
                show.seek(timeline: t, rotation: 0)
                let a = show.frame().approach
                if a > 0, start.isNaN { start = t }
                if a > 0 { end = t } else if !start.isNaN { break }
            }
            return (start, end)
        }
        // fade-in 1.5/a + hold 60/a, spin-down 2·√r; camera moves for 9/m + 36/p + 9/m.
        let base = approachWindow()
        #expect(abs(base.start - 63.5) < 0.02)
        #expect(abs((base.end - base.start) - 54) < 0.05)
        let slowMotion = approachWindow(motion: 0.5)
        #expect(abs(slowMotion.start - 63.5) < 0.02)
        #expect(abs((slowMotion.end - slowMotion.start) - 72) < 0.05)
        let fastAnimation = approachWindow(animation: 2)
        #expect(abs(fastAnimation.start - 32.75) < 0.02)
        #expect(abs((fastAnimation.end - fastAnimation.start) - 54) < 0.05)
        let fastPan = approachWindow(pan: 2)
        #expect(abs(fastPan.start - 63.5) < 0.02)
        #expect(abs((fastPan.end - fastPan.start) - 36) < 0.05)
        let fastRotation = approachWindow(rotation: 4)
        #expect(abs(fastRotation.start - 65.5) < 0.02)
    }

    @Test func noFlyThroughForSmallPolytopesInLargeMode() {
        var s = PolychoraSettings()
        s.polytope = .cell8
        s.flyThrough = .large
        let show = Slideshow(settings: s, randomStart: false)
        for k in 0..<2000 {
            show.seek(timeline: Double(k) * 0.05, rotation: 0)
            #expect(show.frame().approach == 0)
        }
    }
}
