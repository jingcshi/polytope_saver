import AppKit
import Metal
import Testing
import PolytopeKit
@testable import PolychoraRender

@Suite struct InfoCardTests {
    @Test(arguments: PolytopeKind.allCases)
    func regular(_ kind: PolytopeKind) {
        let p = Polytope.make(kind)
        let card = InfoCard(p, selection: nil, slide: nil)
        #expect(card.subtitle.contains(kind.info.schlafli))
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
        #expect(children.compactMap { (($0 as? CATextLayer)?.string as? NSAttributedString)?.string } == ["4"])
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
