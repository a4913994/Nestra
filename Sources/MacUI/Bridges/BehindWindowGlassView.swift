import AppKit
import DesignTokens
import DeviceModels
import SwiftUI

/// Real macOS behind-window translucent glass (`NSVisualEffectView`) with `.followsWindowActiveState`.
public struct BehindWindowGlassBackground: NSViewRepresentable {
    let scheme: ColorScheme
    let cornerRadius: CGFloat

    public init(scheme: ColorScheme, cornerRadius: CGFloat = 0) {
        self.scheme = scheme
        self.cornerRadius = cornerRadius
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        configure(view)
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        configure(nsView)
    }

    private func configure(_ view: NSVisualEffectView) {
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        view.material = scheme == .dark ? .hudWindow : .sidebar
        if cornerRadius > 0 {
            view.wantsLayer = true
            view.layer?.cornerRadius = cornerRadius
            view.layer?.cornerCurve = .continuous
            view.layer?.masksToBounds = true
        }
    }
}

/// Native titlebar-only drag region (`performDrag`).
public struct WindowDragRegion: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView { DragHostView() }
    public func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragHostView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

/// Configures the unified native macOS window once (idempotent via Coordinator to guarantee 0.0% idle CPU).
public struct FramelessWindowConfigurator: NSViewRepresentable {
    let appearanceMode: AppAppearanceMode

    public init(appearanceMode: AppAppearanceMode) {
        self.appearanceMode = appearanceMode
    }

    public final class Coordinator {
        var configuredWindowNumber: Int?
        var lastAppearanceMode: AppAppearanceMode?
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let coord = context.coordinator
        let mode = appearanceMode
        DispatchQueue.main.async {
            if let window = view.window {
                Self.applyIfNeeded(window: window, appearanceMode: mode, coordinator: coord)
            }
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        let coord = context.coordinator
        let mode = appearanceMode
        guard let window = nsView.window else { return }
        if coord.configuredWindowNumber != window.windowNumber || coord.lastAppearanceMode != mode {
            DispatchQueue.main.async {
                Self.applyIfNeeded(window: window, appearanceMode: mode, coordinator: coord)
            }
        }
    }

    @MainActor
    private static func applyIfNeeded(window: NSWindow, appearanceMode: AppAppearanceMode, coordinator: Coordinator) {
        if coordinator.configuredWindowNumber != window.windowNumber {
            coordinator.configuredWindowNumber = window.windowNumber
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
            window.isMovableByWindowBackground = false
            window.toolbar = nil
            window.titlebarSeparatorStyle = .none
            window.autorecalculatesKeyViewLoop = true
            if window.frameAutosaveName.isEmpty {
                window.setFrameAutosaveName("NestCleanMainWindow")
            }
        }
        if coordinator.lastAppearanceMode != appearanceMode {
            coordinator.lastAppearanceMode = appearanceMode
            switch appearanceMode {
            case .darkGlass:
                window.appearance = NSAppearance(named: .darkAqua)
            case .lightGlass:
                window.appearance = NSAppearance(named: .aqua)
            case .system:
                window.appearance = nil
            }
        }
    }
}

public struct NestWindowGlassCanvas: View {
    @Environment(\.colorScheme) private var scheme

    public init() {}

    public var body: some View {
        BehindWindowGlassBackground(scheme: scheme)
    }
}
