import DeviceModels
import Foundation

/// Pure, side-effect-free Home Screen layout mutation engine.
/// Guarantees invariants on every drag/drop & folder operation:
/// 1. Never duplicates or loses any app icon;
/// 2. Never modifies or deletes locked iOS Widget nodes;
/// 3. Respects iOS's 4-icon Dock limit;
/// 4. Auto-prunes empty folders (or collapses 0-child folders) and redundant empty trailing pages.
public enum HomeScreenLayoutEditor {
    public struct FolderTarget: Identifiable, Sendable, Equatable {
        public let pageIndex: Int
        public let folderIndex: Int
        public let displayName: String
        public let childCount: Int
        public var id: String { "\(pageIndex)-\(folderIndex)-\(displayName)" }
    }

    public static func totalAppCount(in layout: HomeScreenLayout) -> Int {
        var count = layout.dock.filter { $0.type == "app" }.count
        for page in layout.pages {
            for node in page {
                if node.type == "app" {
                    count += 1
                } else if node.type == "folder" {
                    count += (node.children ?? []).filter { $0.type == "app" }.count
                }
            }
        }
        return count
    }

    public static func allFolders(in layout: HomeScreenLayout) -> [FolderTarget] {
        var res: [FolderTarget] = []
        for (pIdx, page) in layout.pages.enumerated() {
            for (nIdx, node) in page.enumerated() where node.type == "folder" {
                res.append(FolderTarget(
                    pageIndex: pIdx,
                    folderIndex: nIdx,
                    displayName: node.displayName,
                    childCount: node.children?.count ?? 0
                ))
            }
        }
        return res
    }

    /// Extracts and removes a single app node (by bundleID) from Dock, any Page, or any Folder.
    private static func detachApp(bundleID: String, from layout: HomeScreenLayout) -> (node: HomeScreenNode, dock: [HomeScreenNode], pages: [[HomeScreenNode]])? {
        var dock = layout.dock
        var pages = layout.pages

        if let dockIdx = dock.firstIndex(where: { $0.type == "app" && $0.bundleID == bundleID }) {
            let removed = dock.remove(at: dockIdx)
            return (removed, dock, pages)
        }

        for pIdx in pages.indices {
            if let appIdx = pages[pIdx].firstIndex(where: { $0.type == "app" && $0.bundleID == bundleID }) {
                let removed = pages[pIdx].remove(at: appIdx)
                return (removed, dock, pages)
            }
            for nIdx in pages[pIdx].indices where pages[pIdx][nIdx].type == "folder" {
                var children = pages[pIdx][nIdx].children ?? []
                if let chIdx = children.firstIndex(where: { $0.type == "app" && $0.bundleID == bundleID }) {
                    let removed = children.remove(at: chIdx)
                    if children.isEmpty {
                        pages[pIdx].remove(at: nIdx)
                    } else {
                        let f = pages[pIdx][nIdx]
                        pages[pIdx][nIdx] = HomeScreenNode(
                            type: "folder",
                            bundleID: nil,
                            displayName: f.displayName,
                            category: f.category,
                            children: children
                        )
                    }
                    return (removed, dock, pages)
                }
            }
        }
        return nil
    }

    private static func finalize(udid: String, dock: [HomeScreenNode], pages: [[HomeScreenNode]], keepTrailingEmptyPage: Bool = false) -> HomeScreenLayout {
        var cleaned = pages
        if !keepTrailingEmptyPage {
            while cleaned.count > 1, cleaned.last?.isEmpty == true {
                cleaned.removeLast()
            }
        }
        if cleaned.isEmpty {
            cleaned = [[]]
        }
        return HomeScreenLayout(udid: udid, dock: dock, pages: cleaned)
    }

    /// Moves an app to the specified page (if `targetPage >= pages.count`, appends a brand-new page!).
    public static func moveApp(bundleID: String, toPage targetPage: Int, in layout: HomeScreenLayout) -> HomeScreenLayout {
        guard let detached = detachApp(bundleID: bundleID, from: layout) else { return layout }
        var pages = detached.pages
        let idx = max(0, targetPage)
        while pages.count <= idx {
            pages.append([])
        }
        pages[idx].append(detached.node)
        return finalize(udid: layout.udid, dock: detached.dock, pages: pages)
    }

    /// Moves an app inside an existing folder at `(targetPage, folderIndex)`.
    public static func moveAppIntoFolder(bundleID: String, targetPage: Int, folderIndex: Int, in layout: HomeScreenLayout) -> HomeScreenLayout {
        guard layout.pages.indices.contains(targetPage),
              layout.pages[targetPage].indices.contains(folderIndex),
              layout.pages[targetPage][folderIndex].type == "folder" else {
            return layout
        }
        // Prevent no-op if already inside this exact folder.
        let targetFolder = layout.pages[targetPage][folderIndex]
        if (targetFolder.children ?? []).contains(where: { $0.bundleID == bundleID }) {
            return layout
        }

        // Remember folder identity before detaching (in case source was on the same page before folderIndex!).
        let targetName = targetFolder.displayName
        let targetChildrenIDs = Set((targetFolder.children ?? []).compactMap(\.bundleID))

        guard let detached = detachApp(bundleID: bundleID, from: layout) else { return layout }
        var pages = detached.pages
        guard pages.indices.contains(targetPage) else { return layout }

        // Relocate folder index cleanly if an item earlier on the same page was removed.
        let resolvedIdx: Int? = {
            if pages[targetPage].indices.contains(folderIndex),
               pages[targetPage][folderIndex].type == "folder",
               pages[targetPage][folderIndex].displayName == targetName {
                return folderIndex
            }
            return pages[targetPage].firstIndex { n in
                n.type == "folder" && n.displayName == targetName &&
                Set((n.children ?? []).compactMap(\.bundleID)) == targetChildrenIDs
            }
        }()

        guard let fIdx = resolvedIdx else { return layout }
        let f = pages[targetPage][fIdx]
        var nextChildren = f.children ?? []
        nextChildren.append(detached.node)
        pages[targetPage][fIdx] = HomeScreenNode(
            type: "folder",
            bundleID: nil,
            displayName: f.displayName,
            category: f.category,
            children: nextChildren
        )
        return finalize(udid: layout.udid, dock: detached.dock, pages: pages)
    }

    /// Merges two apps into a brand-new Folder at the target app's exact position (iOS drag-on-icon gesture!).
    /// Returns the updated layout plus the created folder's `(pageIndex, folderIndex, name)`.
    public static func mergeAppsIntoNewFolder(
        sourceBundleID: String,
        targetBundleID: String,
        preferredName: String? = nil,
        in layout: HomeScreenLayout
    ) -> (layout: HomeScreenLayout, pageIndex: Int, folderIndex: Int, folderName: String)? {
        guard sourceBundleID != targetBundleID else { return nil }
        guard let detached = detachApp(bundleID: sourceBundleID, from: layout) else { return nil }
        var pages = detached.pages

        for pIdx in pages.indices {
            if let tIdx = pages[pIdx].firstIndex(where: { $0.type == "app" && $0.bundleID == targetBundleID }) {
                let targetApp = pages[pIdx][tIdx]
                let autoName: String = {
                    if let p = preferredName, !p.trimmingCharacters(in: .whitespaces).isEmpty { return p }
                    if let c = targetApp.category, !c.isEmpty, c != "未分类", c != "其他应用" { return c }
                    if let c = detached.node.category, !c.isEmpty, c != "未分类", c != "其他应用" { return c }
                    return "新建文件夹"
                }()
                let folder = HomeScreenNode(
                    type: "folder",
                    bundleID: nil,
                    displayName: autoName,
                    category: targetApp.category,
                    children: [targetApp, detached.node]
                )
                pages[pIdx][tIdx] = folder
                let nextLayout = finalize(udid: layout.udid, dock: detached.dock, pages: pages)
                return (nextLayout, pIdx, tIdx, autoName)
            }
        }
        return nil
    }

    /// Creates a new Folder on `targetPage` containing the given `bundleIDs` (supports 1+ selected apps or empty folder).
    public static func createFolder(
        name: String,
        bundleIDs: [String],
        onPage targetPage: Int = 0,
        in layout: HomeScreenLayout
    ) -> (layout: HomeScreenLayout, pageIndex: Int, folderIndex: Int) {
        var cur = layout
        var collected: [HomeScreenNode] = []
        for bid in bundleIDs {
            if let det = detachApp(bundleID: bid, from: cur) {
                collected.append(det.node)
                cur = HomeScreenLayout(udid: cur.udid, dock: det.dock, pages: det.pages)
            }
        }
        var pages = cur.pages
        let pIdx = max(0, min(targetPage, max(0, pages.count - 1)))
        if pages.isEmpty { pages = [[]] }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "新建文件夹" : name.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = HomeScreenNode(
            type: "folder",
            bundleID: nil,
            displayName: cleanName,
            category: collected.first?.category,
            children: collected
        )
        pages[pIdx].append(folder)
        let fIdx = pages[pIdx].count - 1
        return (finalize(udid: cur.udid, dock: cur.dock, pages: pages), pIdx, fIdx)
    }

    public static func renameFolder(pageIndex: Int, folderIndex: Int, newName: String, in layout: HomeScreenLayout) -> HomeScreenLayout {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              layout.pages.indices.contains(pageIndex),
              layout.pages[pageIndex].indices.contains(folderIndex),
              layout.pages[pageIndex][folderIndex].type == "folder" else {
            return layout
        }
        var pages = layout.pages
        let old = pages[pageIndex][folderIndex]
        pages[pageIndex][folderIndex] = HomeScreenNode(
            type: "folder",
            bundleID: nil,
            displayName: trimmed,
            category: old.category,
            children: old.children
        )
        return finalize(udid: layout.udid, dock: layout.dock, pages: pages)
    }

    /// Extracts one app from a folder back onto the parent page (right after the folder).
    public static func extractAppFromFolder(bundleID: String, pageIndex: Int, folderIndex: Int, in layout: HomeScreenLayout) -> HomeScreenLayout {
        guard layout.pages.indices.contains(pageIndex),
              layout.pages[pageIndex].indices.contains(folderIndex),
              layout.pages[pageIndex][folderIndex].type == "folder" else {
            return layout
        }
        var pages = layout.pages
        let folder = pages[pageIndex][folderIndex]
        var children = folder.children ?? []
        guard let chIdx = children.firstIndex(where: { $0.bundleID == bundleID }) else { return layout }
        let extracted = children.remove(at: chIdx)
        if children.isEmpty {
            pages[pageIndex][folderIndex] = extracted
        } else {
            pages[pageIndex][folderIndex] = HomeScreenNode(
                type: "folder",
                bundleID: nil,
                displayName: folder.displayName,
                category: folder.category,
                children: children
            )
            pages[pageIndex].insert(extracted, at: min(folderIndex + 1, pages[pageIndex].count))
        }
        return finalize(udid: layout.udid, dock: layout.dock, pages: pages)
    }

    /// Dissolves an entire folder, placing all of its child apps directly onto the page.
    public static func dissolveFolder(pageIndex: Int, folderIndex: Int, in layout: HomeScreenLayout) -> HomeScreenLayout {
        guard layout.pages.indices.contains(pageIndex),
              layout.pages[pageIndex].indices.contains(folderIndex),
              layout.pages[pageIndex][folderIndex].type == "folder" else {
            return layout
        }
        var pages = layout.pages
        let children = pages[pageIndex][folderIndex].children ?? []
        pages[pageIndex].remove(at: folderIndex)
        pages[pageIndex].insert(contentsOf: children, at: folderIndex)
        return finalize(udid: layout.udid, dock: layout.dock, pages: pages)
    }

    /// Moves an app into the bottom Dock (capped at iOS's 4-icon limit). Returns nil if Dock is already full.
    public static func moveAppToDock(bundleID: String, in layout: HomeScreenLayout) -> HomeScreenLayout? {
        if layout.dock.contains(where: { $0.bundleID == bundleID }) {
            return layout
        }
        guard layout.dock.count < 4 else { return nil }
        guard let detached = detachApp(bundleID: bundleID, from: layout) else { return layout }
        var dock = detached.dock
        dock.append(detached.node)
        return finalize(udid: layout.udid, dock: dock, pages: detached.pages)
    }

    /// Appends a new empty page to the layout (explicitly preserved so user can drop icons onto it).
    public static func addEmptyPage(to layout: HomeScreenLayout) -> HomeScreenLayout {
        var pages = layout.pages
        pages.append([])
        return finalize(udid: layout.udid, dock: layout.dock, pages: pages, keepTrailingEmptyPage: true)
    }
}
