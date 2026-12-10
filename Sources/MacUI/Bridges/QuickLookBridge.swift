import AppKit
import Quartz

/// Thin AppKit bridge exposing native macOS Spacebar Quick Look (`QLPreviewPanel`) to SwiftUI views.
@MainActor
public final class QuickLookCoordinator: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    public static let shared = QuickLookCoordinator()
    private var previewURLs: [URL] = []

    public func preview(urls: [URL], startingAt index: Int = 0) {
        guard !urls.isEmpty else { return }
        self.previewURLs = urls
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        panel.currentPreviewItemIndex = min(max(0, index), urls.count - 1)
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    public nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { previewURLs.count }
    }

    public nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let url: URL? = MainActor.assumeIsolated {
            guard index >= 0 && index < previewURLs.count else { return nil }
            return previewURLs[index]
        }
        return url as NSURL?
    }
}
