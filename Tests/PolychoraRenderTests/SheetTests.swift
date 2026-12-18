import AppKit
import Testing
@testable import PolychoraRender

@Suite struct SheetTests {
    @Test @MainActor func colorsListsAllShippedPolytopesInTreeOrder() throws {
        _ = NSApplication.shared
        let sheet = ConfigureSheet(settings: .init()) { _ in }
        sheet.select(tab: 1)
        let tabs = try #require(sheet.view.subviews.compactMap { $0 as? NSTabView }.first)
        let page = try #require(tabs.selectedTabViewItem?.view)
        func menus(_ view: NSView) -> [NSPopUpButton] {
            if let menu = view as? NSPopUpButton { return [menu] }
            return view.subviews.flatMap(menus)
        }
        let list = menus(page)
        #expect(list.count == 1)
        #expect(list.first?.itemTitles == Taxonomy.shippedNodes.filter(\.isLeaf).map(\.name))
    }

    @Test @MainActor func fitsSettingsHost() throws {
        _ = NSApplication.shared
        let sheet = ConfigureSheet(settings: .init()) { _ in }
        let view = sheet.view
        #expect(view.fittingSize.width <= 470)
        let window = sheet.window
        let tabs = try #require(view.subviews.compactMap { $0 as? NSTabView }.first)
        for index in 0..<4 {
            sheet.select(tab: index)
            for width in [470, 375, 470] {
                window.setContentSize(NSSize(width: width, height: 490))
                view.layoutSubtreeIfNeeded()
                #expect(view.bounds.width == CGFloat(width))
                for child in view.subviews {
                    #expect(child.frame.minX >= 0 && child.frame.maxX <= view.bounds.width,
                            "\(type(of: child)) \(child.frame) in \(view.bounds)")
                }
                let page = try #require(tabs.selectedTabViewItem?.view as? NSScrollView)
                #expect(page.hasHorizontalScroller)
                if width == 470 {
                    #expect(page.documentView!.frame.width <= page.contentSize.width + 1)
                    if index == 0 {
                        let grid = try #require(page.documentView?.subviews.compactMap { $0 as? NSGridView }.first)
                        let tree = try #require(grid.cell(atColumnIndex: 0, rowIndex: 0).contentView as? PolytopeTreeView)
                        let outline = try #require(tree.documentView as? NSOutlineView)
                        outline.expandItem(nil, expandChildren: true)
                        view.layoutSubtreeIfNeeded()
                        let last = outline.rect(ofColumn: 1).maxX
                        #expect(last <= tree.contentSize.width, "Mode column ends at \(last), viewport \(tree.contentSize.width)")
                    }
                } else {
                    #expect(page.documentView!.frame.width > page.contentSize.width)
                }
            }
        }
    }
}
