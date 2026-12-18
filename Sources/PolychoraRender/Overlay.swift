import AppKit
import QuartzCore
import PolytopeKit

/// Four-corner text overlay drawn with Core Animation over the Metal view.
final class OverlayView: NSView {
    private enum Corner { case topLeft, topRight, bottomLeft, bottomRight }

    private let title = CATextLayer()
    private let projection = CATextLayer()
    private let table = CATextLayer()
    private let clock = CATextLayer()
    private let fpsLayer = CATextLayer()

    private var infoKey = ""
    private var clockKey = ""
    private let clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    weak var renderer: Renderer? { didSet { invalidate() } }
    var theme: Theme = .ink { didSet { invalidate() } }
    var showInfo = true { didSet { invalidate() } }
    var showClock = true { didSet { clock.isHidden = !showClock } }
    var showFPS = false { didSet { fpsLayer.isHidden = !showFPS; fpsKey = "" } }
    /// Measured frame rate; shown under the phase indicator (top right) when `showFPS` is on.
    var fps: Double = 0
    private var fpsKey = ""

    private var infoLayers: [CATextLayer] { [title, projection, table] }

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        for l in infoLayers + [clock, fpsLayer] {
            l.isWrapped = false
            l.actions = ["contents": NSNull(), "opacity": NSNull(), "bounds": NSNull(), "position": NSNull()]
            layer!.addSublayer(l)
        }
        projection.alignmentMode = .right
        clock.alignmentMode = .right
        fpsLayer.alignmentMode = .right
        fpsLayer.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func invalidate() { infoKey = ""; clockKey = ""; fpsKey = "" }

    private var unit: CGFloat { max(min(bounds.width, bounds.height), 200) / 1000 }
    private var margin: CGFloat { 40 * unit }

    private func textColor(_ corner: Corner) -> NSColor {
        var c = theme.text
        if let t = theme.cardText {
            switch corner {
            case .topLeft: c = t.topLeft
            case .topRight: c = t.topRight
            case .bottomLeft: c = t.bottomLeft
            case .bottomRight: c = t.bottomRight
            }
        }
        return NSColor(srgbRed: CGFloat(linearToSRGB(c.x)), green: CGFloat(linearToSRGB(c.y)),
                       blue: CGFloat(linearToSRGB(c.z)), alpha: 1)
    }

    private func style(_ corner: Corner, _ size: CGFloat, _ weight: NSFont.Weight, _ alpha: CGFloat, kern: CGFloat = 0,
                       monospacedDigits: Bool = false) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 4 * unit
        let font = monospacedDigits ? NSFont.monospacedDigitSystemFont(ofSize: size * unit, weight: weight)
                                    : NSFont.systemFont(ofSize: size * unit, weight: weight)
        return [.font: font, .foregroundColor: textColor(corner).withAlphaComponent(alpha),
                .kern: kern * unit, .paragraphStyle: p]
    }

    private func place(_ l: CATextLayer, _ s: NSAttributedString, _ corner: Corner, dy: CGFloat = 0) {
        l.string = s
        let size = s.boundingRect(with: CGSize(width: 10000, height: 10000), options: [.usesLineFragmentOrigin]).size
        let w = ceil(size.width) + 4, h = ceil(size.height) + 4, m = margin
        let x = (corner == .topLeft || corner == .bottomLeft) ? m : bounds.width - m - w
        let y = (corner == .bottomLeft || corner == .bottomRight) ? m + dy : bounds.height - m - h + dy
        l.frame = CGRect(x: x, y: y, width: w, height: h)
    }

    func update(_ frame: FrameState) {
        let scale = window?.backingScaleFactor ?? 2
        let selection = showInfo ? renderer?.cardSelection(frame) : nil
        let phase = frame.caption?.title ?? frame.phaseLabel
        let surfaces = renderer?.surfaces ?? .none
        let key = "\(frame.kind.rawValue)|\(phase)|\(frame.caption?.note ?? "")|\(bounds.size)|\(scale)|\(showInfo)"
            + "|\(surfaces.rawValue)|\(selection?.index ?? -1)|\(selection?.revision ?? 0)"
        if key != infoKey {
            infoKey = key
            if showInfo, let renderer {
                let card = InfoCard(renderer.polytope(frame.kind), selection: selection, slide: frame.caption,
                                    surfaces: surfaces)
                placeCard(card, phase: phase, scale: scale)
            } else {
                infoLayers.forEach { $0.isHidden = true }
            }
        }
        infoLayers.forEach { $0.opacity = Float(frame.fade) }
        drift(scale: scale)

        let now = clockFormatter.string(from: Date())
        let ckey = "\(now)|\(bounds.size)|\(scale)"
        if ckey != clockKey {
            clockKey = ckey
            clock.contentsScale = scale
            let s = NSAttributedString(string: now, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 78 * unit, weight: .light),
                .foregroundColor: textColor(.bottomRight).withAlphaComponent(0.8),
                .kern: 2 * unit,
            ])
            place(clock, s, .bottomRight, dy: -6 * unit)
        }

        if showFPS {
            let text = String(format: "%.2f fps", fps)
            let fkey = "\(text)|\(bounds.size)|\(scale)|\(infoKey)"
            if fkey != fpsKey {
                fpsKey = fkey
                fpsLayer.contentsScale = scale
                let s = NSAttributedString(string: text, attributes: style(.topRight, 16, .regular, 0.5, kern: 0.6,
                                                                           monospacedDigits: true))
                place(fpsLayer, s, .topRight, dy: projection.isHidden ? 0 : -projection.frame.height - 4 * unit)
            }
        }
    }

    /// Burn-in protection: all text slides along a billiard path inside a ±12-unit box (within the
    /// 40-unit margin). Closed form from wall-clock time; offsets snap to device pixels to keep text crisp.
    private func drift(scale: CGFloat) {
        let half = 12 * unit
        let t = Date().timeIntervalSinceReferenceDate
        func bounce(_ speed: Double) -> CGFloat {
            let s = (speed * Double(unit) * t).truncatingRemainder(dividingBy: Double(4 * half))
            return CGFloat(abs(s - Double(2 * half))) - half    // triangle wave in [−half, half]
        }
        let dx = (bounce(0.13) * scale).rounded() / scale
        let dy = (bounce(0.08) * scale).rounded() / scale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.sublayerTransform = CATransform3DMakeTranslation(dx, dy, 0)
        CATransaction.commit()
    }

    func placeCard(_ card: InfoCard, phase: String, scale: CGFloat) {
        infoLayers.forEach { $0.contentsScale = scale; $0.isHidden = false }
        place(title, titleText(card, .topLeft), .topLeft)
        drawDiagram(card, scale: scale)
        place(projection, NSAttributedString(string: phase,
                                             attributes: style(.topRight, 16, .regular, 0.5, kern: 0.6)), .topRight)
        place(table, details(card), .bottomLeft)
    }

    private func titleText(_ card: InfoCard, _ corner: Corner) -> NSMutableAttributedString {
        let s = NSMutableAttributedString()
        s.append(NSAttributedString(string: card.title + "\n", attributes: style(corner, 45, .light, 0.9, kern: 0.5)))
        // Reserve the subtitle line for the diagram and its independently positioned symbol.
        s.append(NSAttributedString(string: card.diagram == nil ? card.subtitle : " ",
                                    attributes: style(corner, 21, .regular, 0.7, kern: 1)))
        return s
    }

    private func details(_ card: InfoCard) -> NSAttributedString {
        let label = style(.bottomLeft, 16, .regular, 0.55, kern: 0.6)
        let value = style(.bottomLeft, 16, .regular, 0.8, kern: 0.6, monospacedDigits: true)
        let highlight = style(.bottomLeft, 16, .medium, 1, kern: 0.6, monospacedDigits: true)
        let counts = style(.bottomLeft, 16, .regular, 0.8, kern: 0.6, monospacedDigits: true)
        let s = NSMutableAttributedString(string: card.counts, attributes: counts)
        var previousLabel = ""
        for row in card.rows {
            for (index, field) in row.enumerated() {
                let prefix = index == 0 ? "\n" : "      "
                // Continuation rows align with the first value, including proportional fonts.
                if !field.label.isEmpty { previousLabel = field.label }
                let ink = field.label.isEmpty ? style(.bottomLeft, 16, .regular, 0, kern: 0.6) : label
                s.append(NSAttributedString(string: prefix + previousLabel + "  ", attributes: ink))
                s.append(NSAttributedString(string: field.value, attributes: field.highlighted ? highlight : value))
            }
        }
        if card.note != nil || renderer?.surfaces == .cells {
            // Keep the inventory anchored through a fly-through or projection change.
            s.append(NSAttributedString(string: "\n" + (card.note ?? " "), attributes: value))
        }
        return s
    }

    private func drawDiagram(_ card: InfoCard, scale: CGFloat) {
        title.sublayers = nil
        guard let chain = card.diagram else { return }
        let start = 8 * unit
        let spacing = 36 * unit
        let y = title.bounds.height - 74 * unit
        let color = textColor(.topLeft).withAlphaComponent(0.8).cgColor
        let path = CGMutablePath()
        for i in 0...3 {
            let x = start + CGFloat(i) * spacing
            let dot = CALayer()
            dot.frame = CGRect(x: x - 3 * unit, y: y - 3 * unit, width: 6 * unit, height: 6 * unit)
            dot.cornerRadius = 3 * unit
            dot.backgroundColor = color
            title.addSublayer(dot)
            if chain.active.contains(i) {
                path.addEllipse(in: dot.frame.insetBy(dx: -4 * unit, dy: -4 * unit))
            }
            guard i < 3 else { continue }
            path.move(to: CGPoint(x: x + 3 * unit, y: y))
            path.addLine(to: CGPoint(x: x + 33 * unit, y: y))
            if chain.orders[i] != 3 {
                let label = CATextLayer()
                label.contentsScale = scale
                label.string = NSAttributedString(string: String(chain.orders[i]), attributes: style(.topLeft, 16, .medium, 0.8))
                label.alignmentMode = .center
                label.frame = CGRect(x: x + 8 * unit, y: y + unit, width: 20 * unit, height: 20 * unit)
                title.addSublayer(label)
            }
        }
        let lines = CAShapeLayer()
        lines.frame = title.bounds
        lines.path = path
        lines.strokeColor = color
        lines.fillColor = nil
        lines.lineWidth = 1.5 * unit
        title.addSublayer(lines)

        let symbol = CATextLayer()
        let text = NSAttributedString(string: card.subtitle, attributes: style(.topLeft, 21, .regular, 0.7, kern: 1))
        symbol.contentsScale = scale
        symbol.string = text
        symbol.frame = CGRect(x: start + 3 * spacing + 24 * unit, y: y - text.size().height / 2,
                              width: ceil(text.size().width) + 2, height: text.size().height)
        title.addSublayer(symbol)
    }
}

extension Renderer {
    /// Composite the overlay onto a snapshot (points == pixels / scale).
    public func compositeOverlay(_ frame: FrameState, settings: PolychoraSettings, onto image: CGImage,
                                 scale: CGFloat = 2) -> CGImage? {
        let w = image.width, h = image.height
        let overlay = OverlayView(frame: NSRect(x: 0, y: 0, width: CGFloat(w) / scale, height: CGFloat(h) / scale))
        overlay.renderer = self
        overlay.theme = Theme.named(settings.theme)
        overlay.showInfo = settings.showInfo
        overlay.showClock = settings.showClock
        overlay.showFPS = settings.showFPS
        overlay.update(frame)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: image.colorSpace ?? colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: scale, y: scale)
        overlay.layer!.render(in: ctx)
        return ctx.makeImage()
    }
}

func linearToSRGB(_ x: Float) -> Float {
    x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
}
