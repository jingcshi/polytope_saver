import Foundation
import PolytopeKit

struct CardSelection {
    let index, count: Int
    let group: CellSelection
    let revision: Int
}

/// Layout-independent content. Only the inventory and highlighted types depend on incidence.
struct InfoCard {
    struct Field {
        let label, value: String
        var highlighted = false
        init(_ label: String, _ value: String, highlighted: Bool = false) {
            self.label = label
            self.value = value
            self.highlighted = highlighted
        }
    }

    let title, subtitle, counts: String
    let diagram: WythoffChain?
    let rows: [[Field]]
    let note: String?

    init(_ p: Polytope, selection: CardSelection?, slide: SlideCaption?, template: PolytopeProfile? = nil) {
        let i = p.kind.info, n = p.geometry.inventory
        let profile = template ?? i.profile
        title = i.name
        var total = "\(n.vertices) vertices · \(n.edges) edges · \(n.faces) faces · \(n.cells) cells"
        var fields = [[Field]]()
        let active = Set(selection?.group.cells.map { p.geometry.cells[$0].type } ?? [])
        var interpretation: String?
        let figure = Field("vertex figure", i.vertexFigure)
        let symmetry = Field("symmetry", "\(i.symmetry) · order \(i.symmetryOrder)")
        switch profile {
        case .regular, .star:
            diagram = nil
            subtitle = [i.altName, i.schlafli].filter { !$0.isEmpty }.joined(separator: "   ")
            let angle = String(format: "%.2f°", i.dichoralAngle).replacingOccurrences(of: ".00°", with: "°")
            let cells = Field("cells", i.cellType, highlighted: active.contains(i.cellType))
            let dual = Field("dual", i.dual)
            fields.append([Field("faces", i.faceType), cells])
            fields.append([figure, Field("dichoral angle", angle)])
            fields.append([symmetry, dual])
            if case .star(let density) = profile {
                total += " · χ = \(n.characteristic)"
                if let density { fields.append([Field("density", String(density))]) }
            } else if i.analogue != "none" {
                fields.append([Field("3D analogue", i.analogue)])
            }
        case .uniform, .exceptional:
            subtitle = i.altName
            if case .uniform(let chain) = profile { diagram = chain } else { diagram = nil }
            if case .exceptional(let text) = profile { interpretation = text }
            let names = [3: "triangles", 4: "squares", 5: "pentagons", 6: "hexagons", 8: "octagons",
                         10: "decagons", 12: "dodecagons"]
            for (k, entry) in n.cellTypes.sorted(by: { $0.key < $1.key }).enumerated() {
                fields.append([Field(k == 0 ? "cells" : "", "\(entry.value) \(entry.key)",
                                     highlighted: active.contains(entry.key))])
            }
            let polygons = n.faceSizes.sorted { $0.key < $1.key }.map { size, count in
                "\(count) \(names[size] ?? "\(size)-gons")"
            }
            fields.append([Field("faces", polygons.joined(separator: " · "))])
            fields.append([figure, symmetry])
        }
        counts = total
        rows = fields
        if let s = selection {
            let position = "\(s.index + 1) of \(s.count)"
            let size = s.group.cells.count
            switch s.group.kind {
            case .ring:
                let members = active.count == 1 ? active.first! : "cells"
                interpretation = "Ring \(position) · \(size) \(members) joined face to face"
            case .single: interpretation = "Cell \(position)"
            case .orbit: interpretation = "Rotation orbit \(position) · \(size) cells"
            case .cellType, .layer: interpretation = "Selection \(position) · \(size) \(size == 1 ? "cell" : "cells")"
            }
        }
        note = slide?.note ?? interpretation
    }
}
