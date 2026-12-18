import Foundation
import simd
import PolytopeKit

public struct SlideCaption: Equatable, Sendable {
    public let title: String
    public let note: String

    public init(title: String, note: String) {
        self.title = title
        self.note = note
    }
}

/// Everything the renderer and overlay need for one frame.
public struct FrameState {
    public var kind: PolytopeKind
    public var rotation: Mat4
    /// 0 = flat polytope in perspective projection, 1 = stereographic.
    public var stereo: Double
    /// Global visibility for transitions, 0…1.
    public var fade: Double
    /// Camera position from the viewing distance (0) to the projection centre (1).
    public var approach: Double = 0
    /// Panorama yaw at the projection centre, radians.
    public var yaw: Double = 0
    public var stage: Stage = .view
    public var caption: SlideCaption?
    /// Cell highlighting: the integer part picks the highlighted Hopf ring (modulo the ring count),
    /// the fraction drives the hand-over to the next.
    public var highlight: Double = 0
    /// Disco colour drift follows spin, independently of ring scheduling.
    public var discoTime: Double = 0
    public var highlightHandoverStart: Double = Slideshow.handoverStart(ringSpeed: 1)
    /// How far the frame outside the highlighted ring is dimmed (Cells mode): 1 while viewing, 0 through
    /// a fly-through. Released during the spin-down before it, restored during the morph (or spin-up) after.
    public var focus: Double = 1

    /// What the phase indicator shows; changes on events (spin-down done, withdraw done, morph start)
    /// rather than tracking the numbers.
    public enum Stage: Sendable { case view, flyThrough, transition }

    public var projectionLabel: String {
        switch stereo {
        case ..<0.001: return "perspective projection"
        case 0.999...: return "stereographic projection"
        default: return "perspective → stereographic"
        }
    }

    public var phaseLabel: String {
        switch stage {
        case .view: return projectionLabel
        case .flyThrough: return (stereo < 0.5 ? "perspective" : "stereographic") + " fly-through"
        case .transition: return "perspective → stereographic"
        }
    }
}

/// Per polytope: [fade in] [rotate] [fly-through?] [morph] [rotate] [fly-through?] [fade out].
/// With a fixed projection the morph is replaced by a second rotate and the last fly-through is dropped.
/// A fly-through stops the rotation, moves the camera to the projection centre, pans 360°, and
/// withdraws along the same path; rotation spins back up in the following phase.
public final class Slideshow {
    public var settings: PolychoraSettings { didSet { rebuildOrder() } }

    /// Durations with every speed at 1.
    private enum Base {
        static let hold = 60.0, morph = 5.0, fade = 3.0
        static let spin = 2.0
        static let approach = 9.0, panorama = 36.0, withdraw = 9.0
    }

    private struct Durations {
        let hold, fade, morph, spin, approach, panorama, withdraw: Double
        var fly: Double { spin + approach + panorama + withdraw }
    }

    /// Animation speed scales the still-camera phases (hold, fades, morph); pan speed the panorama; motion speed the
    /// camera travel. Spin-up/down use angular acceleration ∝ √ω, so they last ∝ ω/√ω = √(rotation speed).
    private var durations: Durations {
        let a = 1 / settings.animationSpeed, m = 1 / settings.motionSpeed
        return Durations(hold: Base.hold * a, fade: Base.fade * a, morph: Base.morph * a,
                         spin: Base.spin * max(settings.speed, 0.01).squareRoot(),
                         approach: Base.approach * m, panorama: Base.panorama / settings.panSpeed,
                         withdraw: Base.withdraw * m)
    }
    /// Seconds for the natural rotation to advance by one symmetry period at speed 1.
    public let periodSeconds = 15.0
    /// The last seconds of each highlight slot, during which the ring hands over to the next.
    public static let highlightHandoverSeconds = 2.0
    /// Seconds each Hopf ring (or 5-cell cell) is highlighted, hand-over included: 6 s at ring speed 1,
    /// the time before the hand-over scaling by 1 / ringSpeed.
    public static func highlightSeconds(ringSpeed: Double) -> Double {
        highlightHandoverSeconds + 4 / max(ringSpeed, 0.01)
    }
    static func handoverStart(ringSpeed: Double) -> Double {
        1 - highlightHandoverSeconds / highlightSeconds(ringSpeed: ringSpeed)
    }

    private(set) public var timelineTime: Double = 0
    private(set) public var rotationTime: Double = 0
    /// Seconds of rotation at full spin, regardless of the speed dials: the highlight clock, which
    /// pauses whenever the polytope stops (fly-through, including the pan).
    private(set) public var highlightTime: Double = 0
    private var ringTime: Double = 0
    private var order: [PolytopeKind] = []
    private var offset = 0
    private var stereoOverride: Double?
    private var cameraOverride: (approach: Double, yaw: Double)?

    public init(settings: PolychoraSettings, randomStart: Bool = true) {
        self.settings = settings
        rebuildOrder()
        if randomStart { offset = Int.random(in: 0..<order.count) }
    }

    private func rebuildOrder() {
        order = settings.polytope.map { [$0] } ?? settings.shownKinds
        offset %= max(order.count, 1)
    }

    // MARK: Phases

    private enum Kind { case fadeIn, rotate, morph, fly, fadeOut }
    private struct Phase { let kind: Kind; let duration: Double; let stereo: Double }

    private func phases(_ kind: PolytopeKind) -> [Phase] {
        let d = durations, h = d.hold
        let fly = settings.mode(of: kind) == .flyThrough
        let halfFade = d.fade / 2
        let first: Double = settings.projection == .stereographic ? 1 : 0
        var out = [Phase(kind: .fadeIn, duration: halfFade, stereo: first)]
        func view(_ s: Double, flyAfter: Bool) {
            out.append(Phase(kind: .rotate, duration: h, stereo: s))
            if fly && flyAfter { out.append(Phase(kind: .fly, duration: d.fly, stereo: s)) }
        }
        switch settings.projection {
        case .alternate:
            view(0, flyAfter: true)
            out.append(Phase(kind: .morph, duration: d.morph, stereo: 0))
            view(1, flyAfter: true)
        case .perspective, .stereographic:
            let s: Double = settings.projection == .stereographic ? 1 : 0
            view(s, flyAfter: true)
            view(s, flyAfter: false)
        }
        out.append(Phase(kind: .fadeOut, duration: halfFade, stereo: out.last!.stereo))
        return out
    }

    private func segmentLength(_ kind: PolytopeKind) -> Double { phases(kind).reduce(0) { $0 + $1.duration } }

    private struct Sample {
        var spin = 1.0, stereo = 0.0, fade = 1.0, approach = 0.0, yaw = 0.0, focus = 1.0
        var stage = FrameState.Stage.view
        var secondsToStop = Double.infinity
    }

    /// Stage once phase `kind` has completed, given the stage before it.
    private static func stage(after kind: Kind, from s: FrameState.Stage) -> FrameState.Stage {
        switch kind {
        case .fly: return .flyThrough
        case .morph: return .transition
        case .rotate: return .view
        case .fadeIn, .fadeOut: return s
        }
    }

    /// State at time `tau` into a polytope's segment.
    private func sample(_ kind: PolytopeKind, _ tau: Double) -> Sample {
        let dur = durations
        let list = phases(kind)
        var s = Sample()
        var start = 0.0
        var spinStart = 0.0
        var stage = FrameState.Stage.view
        for (i, ph) in list.enumerated() {
            let end = start + ph.duration
            if tau < end || i == list.count - 1 {
                let local = tau - start
                s.stereo = ph.stereo
                s.stage = ph.kind == .fly && local < dur.spin ? stage : Self.stage(after: ph.kind, from: stage)
                s.spin = rampUp((tau - spinStart) / dur.spin)
                // After a fly-through the dimming returns over the morph, or over the spin-up otherwise.
                if i > 0, list[i - 1].kind == .fly {
                    s.focus = ph.kind == .morph ? smoothstep(0, ph.duration, local)
                            : ph.kind == .fadeOut ? 0 : smoothstep(0, dur.spin, local)
                }
                switch ph.kind {
                case .fadeIn:
                    s.fade = smoothstep(0, ph.duration, local)
                case .rotate:
                    if list[i + 1].kind == .fly { s.secondsToStop = end - tau + dur.spin }
                case .morph:
                    s.stereo = smoothstep(0, ph.duration, local)
                case .fadeOut:
                    s.fade = 1 - smoothstep(0, ph.duration, local)
                    if i > 0, list[i - 1].kind == .fly { s.spin = 0 }
                case .fly:
                    let d = dur.spin, a = dur.approach, pano = dur.panorama, w = dur.withdraw
                    s.secondsToStop = max(0, d - local)
                    s.spin = rampDown(local / d)
                    s.focus = 1 - smoothstep(0, d, local)
                    if local < d {
                        break
                    } else if local < d + a {
                        s.approach = travel((local - d) / a)
                    } else if local < d + a + pano {
                        s.approach = 1
                        s.yaw = 2 * .pi * travel((local - d - a) / pano)
                    } else {
                        s.approach = 1 - travel((local - d - a - pano) / w)
                    }
                }
                return s
            }
            if ph.kind == .fly { spinStart = end }
            stage = Self.stage(after: ph.kind, from: stage)
            start = end
        }
        return s
    }

    // MARK: Timeline

    private var cycle: [PolytopeKind] { order.indices.map { order[($0 + offset) % order.count] } }

    /// Segment index into `cycle` and the segment's start on the timeline.
    private func locate(_ t: Double) -> (index: Int, start: Double) {
        let lens = cycle.map(segmentLength)
        let total = lens.reduce(0, +)
        var start = (t / total).rounded(.down) * total
        var i = 0
        while i < lens.count - 1, start + lens[i] <= t { start += lens[i]; i += 1 }
        return (i, start)
    }

    public func advance(by dt: Double) {
        let (i, start) = locate(timelineTime)
        let current = cycle[i]
        let state = sample(current, timelineTime - start)
        let spin = state.spin
        timelineTime += dt
        rotationTime += dt * settings.speed * spin
        highlightTime += dt * spin

        // A mixed-cell presentation has an opening sequence, unlike a cyclic
        // tour of equivalent rings. Reset only its selection clock on entry.
        if timelineTime >= start + segmentLength(current) {
            let (next, entry) = locate(timelineTime)
            if !PolytopeKind.classics.contains(cycle[next]) {
                ringTime = timelineTime - entry
                return
            }
        }

        // A staged hand-over has a gap with no volume. Only start one if it can finish before
        // the camera moves, even when spin-down itself lasts less than two seconds.
        guard spin > 0 else { return }
        let slot = Self.highlightSeconds(ringSpeed: settings.ringSpeed)
        let next = (floor(ringTime / slot) + 1) * slot
        let handover = next - Self.highlightHandoverSeconds
        if ringTime <= handover && next - ringTime > state.secondsToStop {
            ringTime = min(ringTime + dt, handover)
        } else {
            ringTime += dt
        }
    }

    public func seek(timeline: Double, rotation: Double, highlight: Double? = nil) {
        timelineTime = timeline
        rotationTime = rotation
        highlightTime = highlight ?? timeline
        ringTime = highlightTime
    }

    /// Jump to the next (+1) or previous (−1) polytope, fully faded in.
    public func skip(_ delta: Int) {
        let c = cycle
        let (i, start) = locate(timelineTime)
        let target = delta > 0 ? start + segmentLength(c[i])
                               : start - segmentLength(c[(i - 1 + c.count) % c.count])
        timelineTime = target + durations.fade / 2
        let (next, _) = locate(timelineTime)
        if !PolytopeKind.classics.contains(c[next]) { ringTime = durations.fade / 2 }
    }

    /// Manual overrides for the preview app and snapshots; nil returns to the timeline.
    public func overrideStereo(_ s: Double?) { stereoOverride = s }
    public func overrideCamera(approach: Double, yaw: Double) { cameraOverride = (approach, yaw) }

    public func frame() -> FrameState {
        let c = cycle
        let (i, start) = locate(timelineTime)
        let kind = c[i]
        let s = sample(kind, timelineTime - start)

        let (natural, period) = kind.naturalRotation
        let angle = rotationTime * period / periodSeconds
        let t = rotationTime
        let drift = Rotation4.plane(0, 1, 0.031 * t) * Rotation4.plane(2, 3, 0.023 * t)
            * Rotation4.plane(0, 2, 0.017 * t) * Rotation4.plane(1, 3, 0.011 * t)
        let base = Rotation4.plane(0, 3, 0.6) * Rotation4.plane(1, 2, 0.4)
        return FrameState(kind: kind, rotation: drift * base * natural.matrix(angle),
                          stereo: stereoOverride ?? s.stereo, fade: s.fade,
                          approach: cameraOverride?.approach ?? s.approach,
                          yaw: cameraOverride?.yaw ?? s.yaw,
                          stage: stereoOverride == nil ? s.stage : .view,
                          highlight: ringTime / Self.highlightSeconds(ringSpeed: settings.ringSpeed),
                          discoTime: highlightTime,
                          highlightHandoverStart: Self.handoverStart(ringSpeed: settings.ringSpeed),
                          focus: stereoOverride == nil ? s.focus : 1)
    }
}

func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)
}

/// Cosine ease 0 → 1 over x ∈ [0, 1]; used for angular-velocity ramps.
func rampUp(_ x: Double) -> Double { x <= 0 ? 0 : x >= 1 ? 1 : (1 - cos(.pi * x)) / 2 }
func rampDown(_ x: Double) -> Double { 1 - rampUp(x) }

/// Position along a move whose velocity eases up to a constant, cruises, and eases down to rest.
/// `ramp` is the fraction of the duration spent accelerating (and again decelerating).
func travel(_ u: Double, ramp a: Double = 0.25) -> Double {
    let x = min(max(u, 0), 1)
    let vmax = 1 / (1 - a)
    func easeIn(_ x: Double) -> Double { vmax * (x / 2 - a / (2 * .pi) * sin(.pi * x / a)) }
    if x < a { return easeIn(x) }
    if x > 1 - a { return 1 - easeIn(1 - x) }
    return vmax * (a / 2 + x - a)
}
