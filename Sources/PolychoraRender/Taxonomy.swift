import PolytopeKit

/// How a polytope, or every polytope under a family, takes part in the slideshow.
public enum PolytopeMode: Int, CaseIterable, Sendable {
    case hide, view, flyThrough

    public var label: String {
        switch self {
        case .hide: return "Hide"
        case .view: return "View only"
        case .flyThrough: return "View and fly-through"
        }
    }
}

/// A node of the polytope taxonomy. Leaves with a `kind` render; the rest are placeholders for later.
public struct TaxonomyNode: Sendable {
    public let id: String
    public let name: String
    public let kind: PolytopeKind?
    /// A leaf's default hue (OKLCH degrees). Without one, a node takes an even share of its parent's range.
    public let hue: Float?
    public let children: [TaxonomyNode]

    init(_ id: String, _ name: String, kind: PolytopeKind? = nil, hue: Float? = nil, _ children: [TaxonomyNode] = []) {
        self.id = id
        self.name = name
        self.kind = kind
        self.hue = hue
        self.children = children
    }

    public var isLeaf: Bool { children.isEmpty }

    var shippedChildren: [TaxonomyNode] {
        children.filter { $0.kind != nil || !$0.shippedChildren.isEmpty }
    }
}

public enum Taxonomy {
    public static let root = TaxonomyNode("polychora", "4D Polychora", [
        TaxonomyNode("convex-regular", "Convex regular polychora", [
            TaxonomyNode("cell5", "5-cell", kind: .cell5, hue: 29),
            TaxonomyNode("cell8", "8-cell", kind: .cell8, hue: 264),
            TaxonomyNode("cell16", "16-cell", kind: .cell16, hue: 100),
            TaxonomyNode("cell24", "24-cell", kind: .cell24, hue: 330),
            TaxonomyNode("cell120", "120-cell", kind: .cell120, hue: 200),
            TaxonomyNode("cell600", "600-cell", kind: .cell600, hue: 145),
        ]),
        TaxonomyNode("star-regular", "Star regular polychora", leaves([
            "Icosahedral 120-cell", "Small stellated 120-cell", "Great 120-cell", "Grand 120-cell",
            "Great stellated 120-cell", "Grand stellated 120-cell", "Great grand 120-cell",
            "Great icosahedral 120-cell", "Grand 600-cell", "Great grand stellated 120-cell",
        ])),
        TaxonomyNode("convex-uniform", "Convex uniform polychora", [
            TaxonomyNode("family-5", "5-cell family", leaves([
                "Rectified 5-cell", "Truncated 5-cell", "Cantellated 5-cell", "Runcinated 5-cell",
                "Bitruncated 5-cell", "Cantitruncated 5-cell", "Runcitruncated 5-cell", "Omnitruncated 5-cell",
            ])),
            TaxonomyNode("family-8-16", "8- / 16-cell family", [
                TaxonomyNode("rectified-tesseract", PolytopeKind.rectifiedTesseract.info.name, kind: .rectifiedTesseract, hue: 230),
                TaxonomyNode("truncated-tesseract", PolytopeKind.truncatedTesseract.info.name, kind: .truncatedTesseract, hue: 65),
            ] + leaves([
                "Cantellated tesseract", "Runcinated tesseract",
                "Bitruncated tesseract", "Truncated 16-cell", "Cantitruncated tesseract",
                "Runcitruncated tesseract", "Runcitruncated 16-cell", "Omnitruncated tesseract",
            ])),
            TaxonomyNode("family-24", "24-cell family", [
                TaxonomyNode("rectified-24-cell", "Rectified 24-cell", kind: .rectified24, hue: 298),
            ] + leaves([
                "Truncated 24-cell", "Cantellated 24-cell", "Runcinated 24-cell",
                "Bitruncated 24-cell", "Cantitruncated 24-cell", "Runcitruncated 24-cell",
                "Omnitruncated 24-cell", "Snub 24-cell",
            ])),
            TaxonomyNode("family-120-600", "120- / 600-cell family", leaves([
                "Rectified 120-cell", "Rectified 600-cell", "Truncated 120-cell", "Truncated 600-cell",
                "Cantellated 120-cell", "Cantellated 600-cell", "Runcinated 120-cell", "Bitruncated 120-cell",
                "Cantitruncated 120-cell", "Cantitruncated 600-cell", "Runcitruncated 120-cell",
                "Runcitruncated 600-cell", "Omnitruncated 120-cell",
            ])),
            TaxonomyNode("special", "Special", [
                TaxonomyNode("grand-antiprism", "Grand antiprism", kind: .grandAntiprism),
            ]),
        ]),
    ])

    private static func leaves(_ names: [String]) -> [TaxonomyNode] {
        names.map { TaxonomyNode($0.lowercased().replacingOccurrences(of: " ", with: "-"), $0) }
    }

    static let shippedNodes: [TaxonomyNode] = {
        func visit(_ node: TaxonomyNode) -> [TaxonomyNode] {
            [node] + node.shippedChildren.flatMap(visit)
        }
        return visit(root)
    }()

    /// Only an explicit range replaces signature hues. Divide it among visible branches,
    /// independent of whether the user has hidden individual polytopes in the slideshow.
    static func customRange(of id: String, ranges: [String: ClosedRange<Float>]) -> ClosedRange<Float>? {
        if let range = ranges[id] { return range }
        guard let parentID = parent(of: id), let range = customRange(of: parentID, ranges: ranges),
              let children = node(parentID)?.shippedChildren,
              let i = children.firstIndex(where: { $0.id == id }) else { return nil }
        let step = (range.upperBound - range.lowerBound) / Float(children.count)
        let lower = range.lowerBound + Float(i) * step
        return lower...min(range.upperBound, lower + step)
    }

    private struct Entry { let node: TaxonomyNode; let parent: String?; let hueRange: ClosedRange<Float> }

    /// Every node by id, with its parent and the hue range it occupies (the root spans the whole wheel;
    /// each node shares its range evenly among its children).
    private static let index: [String: Entry] = {
        var out: [String: Entry] = [:]
        func visit(_ n: TaxonomyNode, parent: String?, range: ClosedRange<Float>) {
            out[n.id] = Entry(node: n, parent: parent, hueRange: range)
            let w = (range.upperBound - range.lowerBound) / Float(max(n.children.count, 1))
            for (i, c) in n.children.enumerated() {
                let lo = range.lowerBound + Float(i) * w
                visit(c, parent: n.id, range: lo...(lo + w))
            }
        }
        visit(root, parent: nil, range: 0...360)
        return out
    }()

    public static func node(_ id: String) -> TaxonomyNode? { index[id]?.node }
    public static func parent(of id: String) -> String? { index[id]?.parent }
    public static func hueRange(of id: String) -> ClosedRange<Float>? { index[id]?.hueRange }

    /// The node and its ancestors, nearest first.
    public static func lineage(of id: String) -> [String] {
        var out: [String] = []
        var cur: String? = id
        while let c = cur, index[c] != nil { out.append(c); cur = index[c]?.parent }
        return out
    }

    /// Every node strictly below `id`.
    public static func descendants(of id: String) -> [String] {
        guard let n = node(id) else { return [] }
        return n.children.flatMap { [$0.id] + descendants(of: $0.id) }
    }

    public static func id(of kind: PolytopeKind) -> String { leaf(for: kind).id }

    public static func leaf(for kind: PolytopeKind) -> TaxonomyNode {
        index.values.first { $0.node.kind == kind }!.node
    }

    /// A leaf's own hue, or the middle of its share of the wheel.
    public static func defaultHue(of id: String) -> Float {
        if let h = node(id)?.hue { return h }
        guard let r = hueRange(of: id) else { return 0 }
        return (r.lowerBound + r.upperBound) / 2
    }
}
