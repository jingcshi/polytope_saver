import AppKit

/// The polytope taxonomy as an outline: one mode menu per node. Choosing a mode for a family sets it
/// for every polytope below it.
final class PolytopeTreeView: NSScrollView, NSOutlineViewDataSource, NSOutlineViewDelegate {
    var modes: [String: PolytopeMode] {
        get { settings.polytopeModes }
        set { settings.polytopeModes = newValue; outline.reloadData() }
    }

    private var settings = PolychoraSettings()
    // NSOutlineView tracks expanded items by object identity.
    private let items = Dictionary(uniqueKeysWithValues: Taxonomy.shippedNodes.map { ($0.id, $0.id as NSString) })
    private let outline = NSOutlineView()
    private static let nameColumn = NSUserInterfaceItemIdentifier("name")
    private static let modeColumn = NSUserInterfaceItemIdentifier("mode")

    init(width: CGFloat, height: CGFloat) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
        let name = NSTableColumn(identifier: Self.nameColumn)
        let mode = NSTableColumn(identifier: Self.modeColumn)
        // Inset outline styling grows the columns as deeper families expand.
        // Keep the menu at its natural width and let the name absorb resize.
        outline.style = .plain
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        mode.width = 158
        name.width = width - mode.width - 2 * outline.intercellSpacing.width - 2
        outline.indentationPerLevel = 12
        outline.addTableColumn(name)
        outline.addTableColumn(mode)
        outline.outlineTableColumn = name
        outline.headerView = nil
        outline.rowHeight = 24
        outline.dataSource = self
        outline.delegate = self
        documentView = outline
        hasVerticalScroller = true
        borderType = .bezelBorder
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: width).isActive = true
        heightAnchor.constraint(equalToConstant: height).isActive = true
        outline.reloadData()
        outline.expandItem(items[Taxonomy.root.id])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func children(of item: Any?) -> [TaxonomyNode] {
        guard let id = item as? String else { return [Taxonomy.root] }
        return Taxonomy.node(id)?.shippedChildren ?? []
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { children(of: item).count }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        items[children(of: item)[index].id]!
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool { !children(of: item).isEmpty }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let id = item as? String, let node = Taxonomy.node(id) else { return nil }
        if tableColumn?.identifier == Self.nameColumn {
            return NSTextField(labelWithString: node.name)
        }
        let menu = NSPopUpButton()
        menu.controlSize = .small
        PolytopeMode.allCases.forEach { menu.addItem(withTitle: $0.label) }
        let modes = Set(([id] + Taxonomy.descendants(of: id)).compactMap { Taxonomy.node($0)?.kind }
            .map { settings.mode(of: $0) })
        if modes.count == 1, let mode = modes.first {
            menu.selectItem(at: mode.rawValue)
        } else {
            menu.addItem(withTitle: "Mixed")
            menu.selectItem(withTitle: "Mixed")
            menu.lastItem?.isHidden = true
        }
        menu.identifier = NSUserInterfaceItemIdentifier(id)
        menu.target = self
        menu.action = #selector(modeChanged(_:))
        return menu
    }

    @objc private func modeChanged(_ sender: NSPopUpButton) {
        guard let id = sender.identifier?.rawValue, let mode = PolytopeMode(rawValue: sender.indexOfSelectedItem) else { return }
        settings.setMode(mode, for: id)
        outline.reloadData()
    }
}
