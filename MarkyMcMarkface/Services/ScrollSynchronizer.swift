import AppKit
import SwiftUI

/// Relates scrollable progress rather than raw pixels: rendered text has a
/// different height from its Markdown source. Scroll events never publish UI state.
@MainActor
final class ScrollSynchronizer: ObservableObject {
    enum Pane { case editor, preview }

    private struct Geometry: Equatable {
        let viewport: NSSize
        let document: NSSize
    }

    private weak var editor: NSScrollView?
    private weak var preview: NSScrollView?
    private var observers: [Pane: [NSObjectProtocol]] = [:]
    private var geometry: [Pane: Geometry] = [:]
    private var origins: [Pane: NSPoint] = [:]
    private var isApplyingScroll = false
    private var lastScrolledPane: Pane = .editor
    private var geometryUpdate: DispatchWorkItem?

    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue, isEnabled else { return }
            lastScrolledPane = .editor
            synchronize(from: .editor)
        }
    }

    func attach(_ scrollView: NSScrollView, to pane: Pane) {
        guard view(for: pane) !== scrollView else { return }
        removeObservers(for: pane)
        if pane == .editor { editor = scrollView } else { preview = scrollView }
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.documentView?.postsFrameChangedNotifications = true
        recordGeometry(for: pane)
        let center = NotificationCenter.default
        var tokens = [center.addObserver(forName: NSView.boundsDidChangeNotification,
            object: scrollView.contentView, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.boundsChanged(in: pane) }
            }]
        if let document = scrollView.documentView {
            tokens.append(center.addObserver(forName: NSView.frameDidChangeNotification,
                object: document, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.recordGeometry(for: pane)
                        self?.scheduleGeometryAlignment()
                    }
                })
        }
        observers[pane] = tokens
        synchronize(from: .editor)
    }

    func disconnect() {
        geometryUpdate?.cancel()
        geometryUpdate = nil
        for pane in [Pane.editor, .preview] { removeObservers(for: pane) }
        editor = nil
        preview = nil
        geometry.removeAll()
        origins.removeAll()
    }

    deinit {
        geometryUpdate?.cancel()
        for token in observers.values.flatMap({ $0 }) { NotificationCenter.default.removeObserver(token) }
    }

    private func view(for pane: Pane) -> NSScrollView? { pane == .editor ? editor : preview }

    private func currentGeometry(of view: NSScrollView) -> Geometry {
        Geometry(viewport: view.contentView.bounds.size, document: view.documentView?.bounds.size ?? .zero)
    }

    private func recordGeometry(for pane: Pane) {
        guard let view = view(for: pane) else { return }
        geometry[pane] = currentGeometry(of: view)
        origins[pane] = view.contentView.bounds.origin
    }

    private func boundsChanged(in pane: Pane) {
        guard let view = view(for: pane), !isApplyingScroll else { return }
        let newGeometry = currentGeometry(of: view)
        let oldOrigin = origins[pane]
        let resized = newGeometry != geometry[pane]
        recordGeometry(for: pane)
        if resized { scheduleGeometryAlignment(); return }
        guard geometryUpdate == nil, oldOrigin != view.contentView.bounds.origin else { return }
        lastScrolledPane = pane
        synchronize(from: pane)
    }

    private func scheduleGeometryAlignment() {
        geometryUpdate?.cancel()
        let update = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.geometryUpdate = nil
            self.synchronize(from: self.lastScrolledPane)
        }
        geometryUpdate = update
        // Let text layout, preview rendering, and split-divider resizing settle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: update)
    }

    func synchronize(from pane: Pane) {
        guard isEnabled, !isApplyingScroll,
              let source = view(for: pane), let sourceDocument = source.documentView,
              let target = view(for: pane == .editor ? .preview : .editor),
              let targetDocument = target.documentView,
              source.contentView.bounds.height > 0, target.contentView.bounds.height > 0 else { return }
        let sourceExtent = max(0, sourceDocument.bounds.height - source.contentView.bounds.height)
        let targetExtent = max(0, targetDocument.bounds.height - target.contentView.bounds.height)
        // A pane that fits entirely cannot provide a meaningful scroll position.
        guard sourceExtent > 0 else { return }
        let sourceY = source.contentView.bounds.minY
        let progress = min(1, max(0, (sourceDocument.isFlipped ? sourceY : sourceExtent - sourceY) / sourceExtent))
        let desiredY = targetDocument.isFlipped ? progress * targetExtent : (1 - progress) * targetExtent
        guard abs(target.contentView.bounds.minY - desiredY) > 0.5 else { return }
        isApplyingScroll = true
        target.contentView.scroll(to: NSPoint(x: target.contentView.bounds.minX, y: desiredY))
        target.reflectScrolledClipView(target.contentView)
        recordGeometry(for: .editor)
        recordGeometry(for: .preview)
        isApplyingScroll = false
    }

    private func removeObservers(for pane: Pane) {
        for token in observers.removeValue(forKey: pane) ?? [] { NotificationCenter.default.removeObserver(token) }
    }
}
