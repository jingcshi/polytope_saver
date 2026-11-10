import AppKit
import PolytopeKit

/// Options sheet shown from System Settings → Screen Saver → Options, in four tabs.
/// The legacy saver presents `window`; the appex embeds `view` in its configuration controller.
/// Every control has a fixed width and the tab view is sized to its largest tab, so `view.fittingSize`
/// is the sheet's exact size.
public final class ConfigureSheet: NSObject {
    public let view: NSView
    public lazy var window: NSWindow = {
        let w = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        w.contentView = view
        return w
    }()
    /// Called on OK/Cancel instead of ending the sheet on its parent window.
    public var onDismiss: (() -> Void)?
    /// Shows the (not yet released) polytope tree on the General tab.
    public static var showsPolytopeTree = false
    private let onSave: (PolychoraSettings) -> Void
    private var settings: PolychoraSettings
    /// The theme whose surface adjustment the Colors tab's sliders currently show.
    private var adjustedTheme: String

    private static let popupWidth: CGFloat = 200, sliderWidth: CGFloat = 240, buttonWidth: CGFloat = 96
    private static let swatchSize: CGFloat = 16

    private let tabs = NSTabView()
    private lazy var tabBar = NSSegmentedControl(labels: [], trackingMode: .selectOne, target: self,
                                                 action: #selector(tabChanged))

    // General
    private let projection = NSPopUpButton()
    private let fly = NSPopUpButton()
    private let theme = NSPopUpButton()
    private let surfaces = NSPopUpButton()
    private let cellMaterial = NSPopUpButton()
    private let info = NSButton(checkboxWithTitle: "Show info card", target: nil, action: nil)
    private let clock = NSButton(checkboxWithTitle: "Show clock", target: nil, action: nil)
    private lazy var tree = PolytopeTreeView(width: 420, height: 220)

    // Colors
    private let hueSliders = PolytopeKind.allCases.map { _ in
        NSSlider(value: 0, minValue: 0, maxValue: 360, target: nil, action: nil)
    }
    private let swatches = PolytopeKind.allCases.map { _ in NSView() }
    private let disco = NSButton(checkboxWithTitle: "Disco palette", target: nil, action: nil)
    private let frameColored = NSButton(checkboxWithTitle: "Apply colors to frame", target: nil, action: nil)
    private let surfacesLabel = ConfigureSheet.heading("")
    private let intensity = ConfigureSheet.logSlider()
    private let opacity = ConfigureSheet.logSlider()

    // Tempo
    private let animation = ConfigureSheet.logSlider()
    private let pan = ConfigureSheet.logSlider()
    private let motion = ConfigureSheet.logSlider()
    private let rotation = ConfigureSheet.logSlider()
    private let ringSpeed = ConfigureSheet.logSlider()

    // Advanced
    private let msaa = NSPopUpButton()
    private let hdr = NSButton(checkboxWithTitle: "HDR (EDR) output", target: nil, action: nil)
    private let detail = NSPopUpButton()
    private let targetFPS = ConfigureSheet.fpsSlider()
    private let fpsReadout = ConfigureSheet.caption("")
    private let fps = NSButton(checkboxWithTitle: "Show frame rate", target: nil, action: nil)

    // Experiments, in `PolychoraSettings.Experiments.paths` order.
    private let experimentBoxes = [
        "Inset cells (95%, not exact geometry)",
    ].map { NSButton(checkboxWithTitle: $0, target: nil, action: nil) }

    // MARK: Controls

    /// Continuous slider over log2 of a ¼×–4× multiplier; tick marks at both ends as in Apple's Flurry.
    private static func logSlider() -> NSSlider {
        let r = PolychoraSettings.speedRange
        let s = NSSlider(value: 0, minValue: log2(r.lowerBound), maxValue: log2(r.upperBound), target: nil, action: nil)
        s.numberOfTickMarks = 2
        s.tickMarkPosition = .below
        s.widthAnchor.constraint(equalToConstant: sliderWidth).isActive = true
        return s
    }

    private static func multiplier(of slider: NSSlider) -> Double { pow(2, slider.doubleValue) }

    /// Discrete slider over `PolychoraSettings.targetFPSSteps`, one tick per value.
    private static func fpsSlider() -> NSSlider {
        let steps = PolychoraSettings.targetFPSSteps
        let s = NSSlider(value: 0, minValue: 0, maxValue: Double(steps.count - 1), target: nil, action: nil)
        s.numberOfTickMarks = steps.count
        s.allowsTickMarkValuesOnly = true
        s.tickMarkPosition = .below
        s.widthAnchor.constraint(equalToConstant: sliderWidth).isActive = true
        return s
    }

    private static func caption(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        l.textColor = .secondaryLabelColor
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }

    /// Slider with captions under it: the first and last at its ends, the rest evenly spread between.
    private static func captioned(_ slider: NSSlider, _ captions: [NSTextField] = ["Slow", "Fast"].map(caption)) -> NSView {
        let box = NSView()
        slider.translatesAutoresizingMaskIntoConstraints = false
        ([slider] + captions).forEach(box.addSubview)
        let first = captions.first!, last = captions.last!
        var constraints = [
            slider.topAnchor.constraint(equalTo: box.topAnchor),
            slider.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            slider.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            first.leadingAnchor.constraint(equalTo: slider.leadingAnchor),
            last.trailingAnchor.constraint(equalTo: slider.trailingAnchor),
            first.bottomAnchor.constraint(equalTo: box.bottomAnchor),
        ]
        constraints += captions.map { $0.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 1) }
        captions.forEach { $0.setContentCompressionResistancePriority(.required, for: .vertical) }
        // Inner captions centre on evenly spaced points spanning the track inset by the knob's half-width.
        let inset: CGFloat = 10, n = CGFloat(captions.count - 1)
        for (i, c) in captions.enumerated().dropFirst().dropLast() {
            let f = CGFloat(i) / n
            constraints.append(NSLayoutConstraint(item: c, attribute: .centerX, relatedBy: .equal, toItem: box,
                                                  attribute: .trailing, multiplier: f, constant: inset * (1 - 2 * f)))
        }
        NSLayoutConstraint.activate(constraints)
        return box
    }

    private static func popup<T>(_ p: NSPopUpButton, _ items: [T], _ label: (T) -> String) {
        items.forEach { p.addItem(withTitle: label($0)) }
        p.widthAnchor.constraint(equalToConstant: popupWidth).isActive = true
    }

    private static func button(_ title: String, _ target: AnyObject, _ action: Selector) -> NSButton {
        NSButton(title: title, target: target, action: action)
    }

    /// Form grid: labels right-aligned, controls left-aligned. Labels of slider rows centre on the slider
    /// rather than on slider + captions.
    private static func grid(_ rows: [[NSView]], sliders: [(NSTextField, NSView)] = []) -> NSGridView {
        let grid = NSGridView(views: rows)
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        grid.rowSpacing = 8
        grid.columnSpacing = 8
        for (label, control) in sliders {
            guard let cell = grid.cell(for: label) else { continue }
            cell.yPlacement = .none
            cell.customPlacementConstraints = [label.centerYAnchor.constraint(equalTo: control.centerYAnchor)]
        }
        // Headings span both columns, so their (changing) text never sizes the label column.
        for r in 0..<grid.numberOfRows {
            let row = grid.row(at: r)
            guard row.numberOfCells > 0, row.cell(at: 0).contentView is Heading else { continue }
            row.mergeCells(in: NSRange(location: 0, length: grid.numberOfColumns))
            row.cell(at: 0).xPlacement = .leading
        }
        return grid
    }

    private final class Heading: NSTextField {}

    /// Section heading, spanning the form's columns.
    private static func heading(_ text: String) -> NSTextField {
        let l = Heading(labelWithString: text)
        l.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        return l
    }

    /// A tab's content: its form at the top, its restore buttons at the bottom right.
    private static func page(_ grid: NSView, restore: [NSButton]) -> NSView {
        let label = NSTextField(labelWithString: "Restore defaults:")
        label.textColor = .secondaryLabelColor
        let row = NSStackView(views: [label] + restore)
        row.spacing = 6
        // The grid is pinned at the top only, so it keeps its natural height on shorter tabs.
        let page = NSView()
        for v in [grid, row] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            page.addSubview(v)
        }
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: page.topAnchor, constant: 14),
            grid.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: page.trailingAnchor, constant: -20),
            row.topAnchor.constraint(greaterThanOrEqualTo: grid.bottomAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -20),
            row.leadingAnchor.constraint(greaterThanOrEqualTo: page.leadingAnchor, constant: 20),
            row.bottomAnchor.constraint(equalTo: page.bottomAnchor, constant: -14),
        ])
        return page
    }

    // MARK: Layout

    public init(settings: PolychoraSettings, onSave: @escaping (PolychoraSettings) -> Void) {
        self.settings = settings
        self.onSave = onSave
        adjustedTheme = settings.theme
        let root = NSView()
        view = root
        super.init()

        Self.popup(projection, PolychoraSettings.Projection.allCases, \.label)
        Self.popup(fly, PolychoraSettings.FlyThrough.allCases, \.label)
        Self.popup(theme, Theme.all, \.name)
        Self.popup(surfaces, PolychoraSettings.Surfaces.allCases, \.label)
        Self.popup(cellMaterial, PolychoraSettings.CellMaterial.allCases, \.label)
        cellMaterial.toolTip = "Material of the cells, when Surfaces is set to Cells."
        surfaces.target = self
        surfaces.action = #selector(surfacesChanged)
        Self.popup(msaa, PolychoraSettings.msaaSteps) { $0 == 1 ? "Off" : "\($0)× MSAA" }
        Self.popup(detail, PolychoraSettings.Detail.allCases, \.label)
        theme.target = self
        theme.action = #selector(themeChanged)

        let all = [Self.button("Restore All", self, #selector(restoreAll))]
        // The tree replaces the fly-through presets once it is shown.
        let first: [(String, NSView)] = Self.showsPolytopeTree ? [("Polytopes:", tree)] : [("Fly-through:", fly)]
        var general: [[NSView]] = (first + [("Projection:", projection), ("Theme:", theme), ("Surfaces:", surfaces),
                                ("Cells:", cellMaterial)])
            .map { [NSTextField(labelWithString: $0.0), $0.1] }
        general += [info, clock].map { [NSGridCell.emptyContentView, $0] }

        var colors: [[NSView]] = [[Self.heading("Signature colors"), NSGridCell.emptyContentView]]
        var colorSliders: [(NSTextField, NSView)] = []
        for (i, kind) in PolytopeKind.allCases.enumerated() {
            let label = NSTextField(labelWithString: kind.info.name + ":")
            let swatch = swatches[i]
            swatch.wantsLayer = true
            swatch.layer?.cornerRadius = 3
            swatch.translatesAutoresizingMaskIntoConstraints = false
            swatch.widthAnchor.constraint(equalToConstant: Self.swatchSize).isActive = true
            swatch.heightAnchor.constraint(equalToConstant: Self.swatchSize).isActive = true
            let slider = hueSliders[i]
            slider.controlSize = .small
            slider.widthAnchor.constraint(equalToConstant: Self.sliderWidth - Self.swatchSize - 6).isActive = true
            slider.target = self
            slider.action = #selector(hueChanged)
            let row = NSStackView(views: [swatch, slider])
            row.spacing = 6
            colors.append([label, row])
        }
        colors += [disco, frameColored].map { [NSGridCell.emptyContentView, $0] }
        colors.append([surfacesLabel, NSGridCell.emptyContentView])
        for (title, slider, ends) in [("Color intensity:", intensity, ["Less", "More"]),
                                      ("Opacity:", opacity, ["Clearer", "Denser"])] {
            let label = NSTextField(labelWithString: title)
            colorSliders.append((label, slider))
            colors.append([label, Self.captioned(slider, ends.map(Self.caption))])
        }
        let toolTip = "Applies to the theme selected on the General tab; each theme keeps its own values."
        [intensity, opacity, surfacesLabel].forEach { $0.toolTip = toolTip }

        var tempo: [[NSView]] = []
        var tempoSliders: [(NSTextField, NSView)] = []
        for (title, slider) in [("Animation speed:", animation), ("Pan speed:", pan), ("Motion speed:", motion),
                                ("Rotation speed:", rotation), ("Ring speed:", ringSpeed)] {
            let label = NSTextField(labelWithString: title)
            tempoSliders.append((label, slider))
            tempo.append([label, Self.captioned(slider)])
        }

        ringSpeed.toolTip = "How quickly the cell highlight moves on to the next Hopf ring. The hand-over itself always takes 2 seconds."
        tempoSliders.last!.0.toolTip = ringSpeed.toolTip

        let fpsLabel = NSTextField(labelWithString: "Target frame rate:")
        let steps = PolychoraSettings.targetFPSSteps
        targetFPS.target = self
        targetFPS.action = #selector(targetFPSChanged)
        fpsReadout.textColor = .labelColor
        let fpsTip = """
            Frames per second to aim for. A display only shows whole divisors of its refresh rate, so other \
            values fall back to the next lower one (90 on a 120 Hz display runs at 60). Check your display's \
            refresh rate and your Mac's graphics performance before choosing above 60: higher rates draw more \
            power and heat.
            """
        fpsLabel.toolTip = fpsTip
        targetFPS.toolTip = fpsTip
        msaa.toolTip = "Antialiasing of the frame. Faces and cells are drawn without MSAA either way."
        detail.toolTip = "Tessellation of edges, faces and cells. Higher keeps stereographic arcs and bubbles smoother."
        var advanced: [[NSView]] = [("Antialiasing:", msaa), ("Surface detail:", detail)]
            .map { [NSTextField(labelWithString: $0.0), $0.1] }
        advanced.append([NSGridCell.emptyContentView, hdr])
        advanced.append([fpsLabel, Self.captioned(targetFPS, [Self.caption("\(steps.first!)"), fpsReadout,
                                                              Self.caption("\(steps.last!)")])])
        advanced.append([NSGridCell.emptyContentView, fps])

        let note = Self.caption("Trials from the rendering review, applying with Surfaces set to Cells.")
        note.preferredMaxLayoutWidth = 300
        note.lineBreakMode = .byWordWrapping
        let experimentList = NSStackView(views: [Self.heading("Trials")] + experimentBoxes + [note])
        experimentList.orientation = .vertical
        experimentList.alignment = .leading
        experimentList.spacing = 8
        experimentList.setCustomSpacing(12, after: experimentBoxes.last!)
        let restore = { (sel: Selector) in [Self.button("Restore this tab", self, sel)] }
        let pages: [(String, NSView)] = [
            ("General", Self.page(Self.grid(general), restore: restore(#selector(restoreGeneral)) + all)),
            ("Colors", Self.page(Self.grid(colors, sliders: colorSliders), restore: restore(#selector(restoreColors)))),
            ("Tempo", Self.page(Self.grid(tempo, sliders: tempoSliders), restore: restore(#selector(restoreTempo)))),
            ("Advanced", Self.page(Self.grid(advanced, sliders: [(fpsLabel, targetFPS)]),
                                   restore: restore(#selector(restoreAdvanced)))),
            ("Experiments", Self.page(experimentList, restore: restore(#selector(restoreExperiments)))),
        ]
        tabBar.segmentCount = pages.count
        for (i, (title, _)) in pages.enumerated() { tabBar.setLabel(title, forSegment: i) }
        tabBar.selectedSegment = 0
        tabs.tabViewType = .noTabsBezelBorder
        var content = NSSize.zero
        for (title, page) in pages {
            let item = NSTabViewItem(identifier: title)
            item.label = title
            item.view = page
            tabs.addTabViewItem(item)
            let size = page.fittingSize
            content = NSSize(width: max(content.width, size.width), height: max(content.height, size.height))
        }
        // The tab view's chrome around its content: measured, since NSTabView doesn't report a fitting size.
        tabs.frame = NSRect(x: 0, y: 0, width: 1000, height: 1000)
        let chrome = NSSize(width: 1000 - tabs.contentRect.width, height: 1000 - tabs.contentRect.height)
        tabs.translatesAutoresizingMaskIntoConstraints = false
        // Below required: System Settings briefly lays the sheet out shorter while presenting it, and a
        // required size would make Auto Layout break the insets instead (they stay broken afterwards).
        for c in [tabs.widthAnchor.constraint(equalToConstant: ceil(content.width + chrome.width)),
                  tabs.heightAnchor.constraint(equalToConstant: ceil(content.height + chrome.height))] {
            c.priority = NSLayoutConstraint.Priority(999)
            c.isActive = true
        }

        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelPressed))
        cancel.keyEquivalent = "\u{1b}"
        let ok = NSButton(title: "OK", target: self, action: #selector(okPressed))
        ok.keyEquivalent = "\r"
        for b in [cancel, ok] { b.widthAnchor.constraint(equalToConstant: Self.buttonWidth).isActive = true }
        let buttons = NSStackView(views: [cancel, ok])

        // Explicit constraints: the tab view's size is fixed, so nothing else may claim its width.
        for v in [tabBar, tabs, buttons] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }
        NSLayoutConstraint.activate([
            // System Settings shows at most ~530 pt of the sheet's height and crops the rest from the top.
            tabBar.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            tabBar.centerXAnchor.constraint(equalTo: tabs.centerXAnchor),
            tabs.topAnchor.constraint(equalTo: tabBar.bottomAnchor, constant: 4),
            tabs.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            tabs.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            buttons.topAnchor.constraint(equalTo: tabs.bottomAnchor, constant: 16),
            buttons.trailingAnchor.constraint(equalTo: tabs.trailingAnchor),
            buttons.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
        ])
        load()
        root.frame.size = root.fittingSize
    }

    /// Opens on a given tab (preview app snapshots).
    public func select(tab index: Int) {
        tabs.selectTabViewItem(at: index)
        tabBar.selectedSegment = index
    }

    @objc private func tabChanged() { tabs.selectTabViewItem(at: tabBar.selectedSegment) }

    // MARK: Settings ↔ controls

    private func load() {
        let s = settings
        projection.selectItem(at: s.projection.rawValue)
        fly.selectItem(at: s.flyThrough.rawValue)
        theme.selectItem(withTitle: s.theme)
        surfaces.selectItem(at: PolychoraSettings.Surfaces.allCases.firstIndex(of: s.surfaces) ?? 1)
        cellMaterial.selectItem(at: s.cellMaterial.rawValue)
        surfacesChanged()
        info.state = s.showInfo ? .on : .off
        clock.state = s.showClock ? .on : .off
        tree.modes = s.polytopeModes

        for (i, kind) in PolytopeKind.allCases.enumerated() { hueSliders[i].doubleValue = Double(s.hue(of: kind)) }
        disco.state = s.disco ? .on : .off
        frameColored.state = s.frameColored ? .on : .off
        adjustedTheme = s.theme
        loadAdjust()

        animation.doubleValue = log2(s.animationSpeed)
        pan.doubleValue = log2(s.panSpeed)
        motion.doubleValue = log2(s.motionSpeed)
        rotation.doubleValue = log2(s.speed)
        ringSpeed.doubleValue = log2(s.ringSpeed)

        msaa.selectItem(at: PolychoraSettings.msaaSteps.firstIndex(of: s.msaa) ?? 2)
        hdr.state = s.hdr ? .on : .off
        detail.selectItem(at: s.detail.rawValue)
        targetFPS.doubleValue = Double(PolychoraSettings.targetFPSSteps.firstIndex(of: s.targetFPS)
                                       ?? PolychoraSettings.targetFPSSteps.firstIndex(of: 60)!)
        fps.state = s.showFPS ? .on : .off
        for (box, path) in zip(experimentBoxes, PolychoraSettings.Experiments.paths) {
            box.state = s.experiments[keyPath: path] ? .on : .off
        }
        targetFPSChanged()
        hueChanged()
    }

    private func collect() {
        settings.projection = .init(rawValue: projection.indexOfSelectedItem) ?? .alternate
        settings.theme = theme.titleOfSelectedItem ?? Theme.ink.name
        let s = surfaces.indexOfSelectedItem, cases = PolychoraSettings.Surfaces.allCases
        settings.surfaces = cases.indices.contains(s) ? cases[s] : .faces
        settings.cellMaterial = .init(rawValue: cellMaterial.indexOfSelectedItem) ?? .acrylic
        settings.showInfo = info.state == .on
        settings.showClock = clock.state == .on
        if Self.showsPolytopeTree {
            settings.polytopeModes = tree.modes
        } else {
            settings.flyThrough = .init(rawValue: fly.indexOfSelectedItem) ?? .large
        }

        for (i, kind) in PolytopeKind.allCases.enumerated() {
            let id = Taxonomy.id(of: kind), hue = Float(hueSliders[i].doubleValue)
            settings.hues[id] = abs(hue - Taxonomy.defaultHue(of: id)) < 0.5 ? nil : hue
        }
        settings.disco = disco.state == .on
        settings.frameColored = frameColored.state == .on
        storeAdjust()

        settings.animationSpeed = Self.multiplier(of: animation)
        settings.panSpeed = Self.multiplier(of: pan)
        settings.motionSpeed = Self.multiplier(of: motion)
        settings.speed = Self.multiplier(of: rotation)
        settings.ringSpeed = Self.multiplier(of: ringSpeed)

        settings.msaa = PolychoraSettings.msaaSteps[max(msaa.indexOfSelectedItem, 0)]
        settings.hdr = hdr.state == .on
        settings.detail = .init(rawValue: detail.indexOfSelectedItem) ?? .medium
        settings.targetFPS = PolychoraSettings.targetFPSSteps[targetFPS.integerValue]
        settings.showFPS = fps.state == .on
        for (box, path) in zip(experimentBoxes, PolychoraSettings.Experiments.paths) {
            settings.experiments[keyPath: path] = box.state == .on
        }
    }

    private func loadAdjust() {
        let a = settings.adjust(for: adjustedTheme)
        intensity.doubleValue = log2(a.intensity)
        opacity.doubleValue = log2(a.opacity)
        surfacesLabel.stringValue = "Surfaces in \(adjustedTheme)"
    }

    private func storeAdjust() {
        let a = PolychoraSettings.SurfaceAdjust(intensity: Self.multiplier(of: intensity), opacity: Self.multiplier(of: opacity))
        settings.surfaceAdjust[adjustedTheme] = abs(log2(a.intensity)) < 0.02 && abs(log2(a.opacity)) < 0.02 ? nil : a
    }

    // MARK: Actions

    @objc private func themeChanged() {
        storeAdjust()
        adjustedTheme = theme.titleOfSelectedItem ?? Theme.ink.name
        loadAdjust()
        hueChanged()
    }

    /// Swatches show each hue in the selected theme's cell colour.
    @objc private func hueChanged() {
        let t = Theme.named(theme.titleOfSelectedItem ?? Theme.ink.name)
        let linear = CGColorSpace(name: CGColorSpace.linearSRGB)!
        for (i, swatch) in swatches.enumerated() {
            let c = t.cellColor(hue: Float(hueSliders[i].doubleValue))
            swatch.layer?.backgroundColor = CGColor(colorSpace: linear, components: [CGFloat(c.x), CGFloat(c.y), CGFloat(c.z), 1])
        }
    }

    @objc private func surfacesChanged() {
        let s = surfaces.indexOfSelectedItem, cases = PolychoraSettings.Surfaces.allCases
        cellMaterial.isEnabled = cases.indices.contains(s) && cases[s] == .cells
    }

    @objc private func targetFPSChanged() {
        fpsReadout.stringValue = "\(PolychoraSettings.targetFPSSteps[targetFPS.integerValue]) fps"
    }

    private func restore(_ change: (inout PolychoraSettings) -> Void) {
        collect()
        change(&settings)
        load()
    }

    @objc private func restoreGeneral() { restore { $0.restoreGeneral() } }
    @objc private func restoreColors() { restore { $0.restoreColors() } }
    @objc private func restoreTempo() { restore { $0.restoreTempo() } }
    @objc private func restoreAdvanced() { restore { $0.restoreAdvanced() } }
    @objc private func restoreExperiments() { restore { $0.restoreExperiments() } }
    @objc private func restoreAll() { restore { $0.restoreAll() } }

    private func close() {
        if let onDismiss {
            onDismiss()
        } else if let w = view.window, let parent = w.sheetParent {
            parent.endSheet(w)
        } else {
            view.window?.close()
        }
    }

    @objc private func cancelPressed() { close() }

    @objc private func okPressed() {
        collect()
        onSave(settings)
        close()
    }
}
