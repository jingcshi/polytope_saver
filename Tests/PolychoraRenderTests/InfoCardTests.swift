import AppKit
import Metal
import Testing
import PolytopeKit
@testable import PolychoraRender

@Suite struct InfoCardTests {
    @Test(arguments: PolytopeKind.allCases)
    func faceModeEmphasis(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        let card = InfoCard(p, selection: nil, slide: nil, surfaces: .faces)
        let highlighted = card.rows.flatMap { $0 }.filter(\.highlighted)
        #expect(highlighted.map(\.label) == ["faces"])
        #expect(card.rows.first?.first?.label == "faces")
        if case .uniform(let chain) = kind.info.profile {
            #expect(card.subtitle == chain.symbol && card.diagram == chain)
            #expect(!card.title.contains("tesseract"))
        }
        let wire = InfoCard(p, selection: nil, slide: nil, surfaces: .none)
        #expect(!wire.rows.flatMap { $0 }.contains { $0.highlighted })
    }

    @Test(arguments: PolytopeKind.classics)
    func regular(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        let card = InfoCard(p, selection: nil, slide: nil)
        #expect(card.subtitle.contains(kind.info.schlafli!))
        #expect(card.counts.hasSuffix("\(p.cells.count) cells"))
        #expect(!card.counts.contains("χ"))
        #expect(card.note == nil)
        #expect(card.rows.flatMap { $0 }.contains { $0.value.hasPrefix(kind.info.symmetry) })
    }

    @Test func notationAndTemplates() {
        let chain = WythoffChain(4, 3, 3, active: [0, 3])
        #expect(chain.symbol == "t₀,₃{4,3,3}")
        let p = Polytope.make(.cell8)
        let uniform = InfoCard(p, selection: nil, slide: nil, template: .uniform(chain))
        #expect(uniform.diagram == chain)
        #expect(!uniform.subtitle.contains("B₄"))
        let star = InfoCard(p, selection: nil, slide: nil, template: .star(density: 2))
        #expect(star.counts.hasSuffix("χ = 0"))
        #expect(star.rows.flatMap { $0 }.contains { $0.label == "density" })
        #expect(!star.rows.flatMap { $0 }.contains { $0.label == "3D analogue" })
        let slide = SlideCaption(title: "Tesseract → Rectified tesseract", note: "Edges → vertices")
        let relation = InfoCard(p, selection: nil, slide: slide, template: .exceptional("Structure"))
        #expect(relation.note == slide.note)
    }

    @Test(arguments: [PolytopeKind.rectifiedTesseract, .truncatedTesseract, .rectified24, .grandAntiprism])
    func highlightsExactlyTheTypesOnStage(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        for (i, group) in p.selections.enumerated() {
            let selection = CardSelection(index: i, count: p.selections.count, group: group, revision: 0)
            let card = InfoCard(p, selection: selection, slide: nil)
            let active = Set(group.cells.map { p.geometry.cells[$0].type })
            let lines = card.rows.flatMap { $0 }.filter(\.highlighted)
            #expect(lines.count == active.count)
            #expect(active.allSatisfy { type in lines.contains { $0.value.hasSuffix(" " + type) } })
            #expect(card.note == group.caption)
            #expect(card.diagram != nil || kind == .grandAntiprism)
        }
    }

    @Test @MainActor func diagramLabelsOnlyNonstandardBonds() throws {
        let p = Polytope.make(.cell8)
        let chain = WythoffChain(4, 3, 3, active: [0, 3])
        let card = InfoCard(p, selection: nil, slide: nil, template: .uniform(chain))
        let view = OverlayView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800))
        view.placeCard(card, phase: "Construction", scale: 2)
        let layers = try #require(view.layer?.sublayers?.compactMap { $0 as? CATextLayer })
        let diagram = try #require(layers.first { $0.sublayers?.isEmpty == false })
        let children = try #require(diagram.sublayers)
        #expect(children.compactMap { $0 as? CAShapeLayer }.count == 1)
        let labels = children.compactMap { $0 as? CATextLayer }
        #expect(labels.compactMap { ($0.string as? NSAttributedString)?.string } == ["4", chain.symbol])
        let paths = children.compactMap { ($0 as? CAShapeLayer)?.path }
        let path = try #require(paths.first)
        let symbol = try #require(labels.last)
        #expect(symbol.frame.minX > path.boundingBoxOfPath.maxX)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice()?.supportsFamily(.apple1) == true))
    @MainActor func followsRendererAndKeepsCornersSeparate() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let renderer = try Renderer(device: #require(MTLCreateSystemDefaultDevice()), sampleCount: 1) {
            try String(contentsOf: root.appendingPathComponent("Shaders/Polychora.metal"), encoding: .utf8)
        }
        renderer.surfaces = .cells
        var frame = Slideshow(settings: PolychoraSettings(), randomStart: false).frame()
        frame.kind = .cell120
        frame.fade = 1
        frame.stage = .view
        frame.focus = 1
        frame.highlight = 0
        let view = OverlayView(frame: NSRect(x: 0, y: 0, width: 540, height: 960))
        view.renderer = renderer
        view.showFPS = true
        view.update(frame)
        let texts = try #require(view.layer?.sublayers?.compactMap { $0 as? CATextLayer }.filter { !$0.isHidden })
        func content() -> String { texts.compactMap { ($0.string as? NSAttributedString)?.string }.joined() }
        #expect(content().contains("Ring 1 of 12"))
        frame.highlight = 1
        view.update(frame)
        #expect(content().contains("Ring 2 of 12"))
        let inventory = try #require(texts.first { ($0.string as? NSAttributedString)?.string.contains("vertices") == true })
        let anchor = inventory.frame.maxY
        frame.stage = .flyThrough
        view.update(frame)
        #expect(!content().contains("Ring "))
        #expect(inventory.frame.maxY == anchor)
        frame.stage = .view
        renderer.surfaces = .faces
        view.update(frame)
        #expect(!content().contains("Ring "))
        func faceFont() throws -> NSFont {
            let text = try #require(inventory.string as? NSAttributedString)
            let range = (text.string as NSString).range(of: "pentagons")
            try #require(range.location != NSNotFound)
            return try #require(text.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)
        }
        let face = try faceFont()
        renderer.surfaces = .none
        view.update(frame)
        let wire = try faceFont()
        #expect(face != wire)
        for (i, layer) in texts.enumerated() {
            #expect(view.bounds.contains(layer.frame))
            for other in texts.dropFirst(i + 1) { #expect(!layer.frame.intersects(other.frame)) }
        }
        frame.caption = SlideCaption(title: "Tesseract → Rectified tesseract", note: "Edges → vertices")
        view.update(frame)
        #expect(content().contains("Tesseract → Rectified tesseract"))
        #expect(content().contains("Edges → vertices"))
    }
}
