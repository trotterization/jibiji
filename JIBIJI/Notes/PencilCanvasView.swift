import PencilKit
import SwiftUI
import UIKit

/// Lets SwiftUI reach the UIKit canvas.
@MainActor
@Observable
final class CanvasController {
    @ObservationIgnored weak var canvasView: PKCanvasView?

    /// The pen case the bar edits. Shared by every page's canvas.
    let tools = InkTools()
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// False while something covers the page (e.g. a sheet); the tool bar hides then.
    private(set) var isFocused = true
    @ObservationIgnored private var undoObservers: [NSObjectProtocol] = []

    init() {
        tools.onChange = { [weak self] in self?.applyTools() }
    }

    /// Makes `canvas` the one the bar drives: its tool, its policy, and its own undo history.
    func attach(_ canvas: NoteCanvasView) {
        canvasView = canvas
        // A new page's canvas starts at zoom 1 and offset 0, whatever the last page was left at.
        viewportDidChange(of: canvas)
        applyTools()
        undoObservers.forEach(NotificationCenter.default.removeObserver)
        undoObservers = [
            .NSUndoManagerCheckpoint, .NSUndoManagerDidCloseUndoGroup,
            .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange,
        ].map { name in
            NotificationCenter.default.addObserver(forName: name, object: canvas.undoManager, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshUndoState() }
            }
        }
        refreshUndoState()
    }

    /// Ink comes only from Apple Pencil, so a finger is free to pan and pinch like a whiteboard.
    /// "Draw with finger" (in the tool bar's settings) opts out. Disposable UI-test notebooks keep
    /// finger drawing, because XCUITest has no Pencil.
    var inkIsPencilOnly = true

    func applyTools() {
        guard let canvas = canvasView else { return }
        canvas.tool = tools.pkTool
        let pencilOnly = (inkIsPencilOnly || UIPencilInteraction.prefersPencilOnlyDrawing) && !tools.allowsFingerDrawing
        canvas.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput
    }

    func undo() {
        canvasView?.undoManager?.undo()
        refreshUndoState()
    }

    func redo() {
        canvasView?.undoManager?.redo()
        refreshUndoState()
    }

    func refreshUndoState() {
        let manager = canvasView?.undoManager
        let undo = manager?.canUndo ?? false
        let redo = manager?.canRedo ?? false
        if canUndo != undo { canUndo = undo }
        if canRedo != redo { canRedo = redo }
    }

    /// The canvas's scroll offset and zoom, so SwiftUI overlays can follow the ink.
    private(set) var contentOffset = CGPoint.zero
    private(set) var zoomScale: CGFloat = 1

    fileprivate func viewportDidChange(of canvas: UIScrollView) {
        if contentOffset != canvas.contentOffset { contentOffset = canvas.contentOffset }
        if zoomScale != canvas.zoomScale { zoomScale = canvas.zoomScale }
    }

    /// Converts a rectangle in page (ink) coordinates to the canvas's visible coordinates.
    func visibleRect(forPageRect rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX * zoomScale - contentOffset.x,
            y: rect.minY * zoomScale - contentOffset.y,
            width: rect.width * zoomScale,
            height: rect.height * zoomScale
        )
    }

    /// Install a model edit as one native undo operation. Native undo/redo notifies
    /// the model, while the initial model-authored change is already accounted for.
    func applyDrawing(_ drawing: PKDrawing, actionName: String = "Replace handwriting", notify: Bool = false) {
        guard let canvas = canvasView as? NoteCanvasView else { return }
        let old = canvas.drawing
        canvas.undoManager?.registerUndo(withTarget: self) { controller in
            controller.applyDrawing(old, actionName: actionName, notify: true)
        }
        canvas.undoManager?.setActionName(actionName)
        canvas.setModelDrawing(drawing)
        if notify { canvas.delegate?.canvasViewDrawingDidChange?(canvas) }
        refreshUndoState()
    }

    /// Brings the tool bar back (e.g. after a sheet closes).
    func focus() {
        isFocused = true
        canvasView?.becomeFirstResponder()
    }

    /// Hides the tool bar while something covers the page (e.g. a sheet), so its undo or
    /// eraser can't change ink the student can't see.
    func resignFocus() {
        isFocused = false
        tools.quickPalette = nil
        canvasView?.resignFirstResponder()
    }
}

/// A PencilKit page. Its tools come from ``InkTools`` and the jibiji tool bar, not the system picker.
struct PencilCanvasView: UIViewRepresentable {
    /// Used only when the canvas is created; later edits flow out through `onDrawingChange`.
    let initialDrawing: PKDrawing
    let controller: CanvasController
    /// For test notebooks: start with the pen and don't save tool changes, so UI tests are
    /// repeatable and never change the palette a student has set up.
    var startsWithPenWithoutSavingTools = false
    /// Lowest page y of suggestion chips, so they can be scrolled into view.
    var noteBottom: CGFloat = 0
    /// How far the floating bar reaches down over the canvas. The page starts below it, and
    /// scrolls up under it.
    var topInset: CGFloat = 0
    let onDrawingChange: @MainActor (PKDrawing) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> NoteCanvasView {
        let canvas = NoteCanvasView()
        canvas.savedDrawing = initialDrawing
        canvas.alwaysBounceVertical = false
        canvas.accessibilityIdentifier = "noteCanvas"
        canvas.configureViewport()

        let coordinator = context.coordinator
        coordinator.onDrawingChange = onDrawingChange
        canvas.delegate = coordinator
        // Double-tap and squeeze, as set in Settings › Apple Pencil.
        canvas.addInteraction(UIPencilInteraction(delegate: coordinator))

        coordinator.controller = controller
        controller.inkIsPencilOnly = !startsWithPenWithoutSavingTools
        #if targetEnvironment(simulator)
        // The Simulator has no Apple Pencil: keep finger drawing there so the page can be written on.
        controller.inkIsPencilOnly = false
        #endif
        controller.tools.load(persisting: !startsWithPenWithoutSavingTools)
        controller.attach(canvas)
        return canvas
    }

    func updateUIView(_ canvas: NoteCanvasView, context: Context) {
        context.coordinator.onDrawingChange = onDrawingChange
        canvas.noteBottom = noteBottom
        canvas.topInset = topInset
    }

    static func dismantleUIView(_ canvas: NoteCanvasView, coordinator: Coordinator) {
        canvas.delegate = nil
        // A page switch replaces the canvas; nothing from the old one may reach a page model afterwards.
        coordinator.onDrawingChange = nil
        coordinator.controller = nil
        canvas.resignFirstResponder()
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate, UIPencilInteractionDelegate {
        var onDrawingChange: (@MainActor (PKDrawing) -> Void)?
        weak var controller: CanvasController?

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            (scrollView as? NoteCanvasView)?.keepRoomForView(growing: false)
            (scrollView as? NoteCanvasView)?.updatePaper()
            controller?.viewportDidChange(of: scrollView)
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? NoteCanvasView)?.keepRoomForView(growing: true)
            (scrollView as? NoteCanvasView)?.updatePaper()
            controller?.viewportDidChange(of: scrollView)
        }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            controller?.viewportDidChange(of: scrollView)
            #if DEBUG
            let before = scrollView.contentOffset
            #endif
            if let canvas = scrollView as? NoteCanvasView {
                // The view stays exactly where the pinch left it, even if fitting the page to its ink moved it.
                let kept = canvas.contentOffset
                canvas.fitContentToInk(ignoringZoomState: true)
                if canvas.contentOffset != kept { canvas.contentOffset = kept }
                canvas.keepRoomForView(growing: true)
            }
            #if DEBUG
            DebugTrace.log("zoom ended scale=\(scale) offset=\(before) -> \(scrollView.contentOffset) content=\(scrollView.contentSize) room=\((scrollView as? NoteCanvasView)?.roomForView ?? .zero)")
            #endif
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            let noteCanvas = canvasView as? NoteCanvasView
            noteCanvas?.fitContentToInk()
            // Opening the saved page isn't an edit.
            if noteCanvas?.isApplyingSavedDrawing == true { return }
            controller?.tools.quickPalette = nil
            onDrawingChange?(canvasView.drawing)
            controller?.refreshUndoState()
        }

        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
            controller?.tools.pencilTap(at: tap.hoverPose?.location)
        }

        func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
            guard squeeze.phase == .ended else { return }
            controller?.tools.pencilSqueeze(at: squeeze.hoverPose?.location)
        }
    }
}

/// Opens the saved page once the canvas has a size, and shows the tool picker in a window.
final class NoteCanvasView: PKCanvasView {
    /// The page to show when the canvas is first laid out. PencilKit doesn't render a drawing
    /// assigned while the canvas is still zero-sized (as it is in `makeUIView`), so it waits until then.
    var savedDrawing: PKDrawing?
    private(set) var isApplyingSavedDrawing = false

    func setModelDrawing(_ next: PKDrawing) {
        isApplyingSavedDrawing = true
        drawing = next
        isApplyingSavedDrawing = false
        fitContentToInk()
    }

    /// Each page's canvas has its own undo history. Without this, every canvas shares the window's
    /// UndoManager, so Undo on one page could be offered for, or act on, another page's strokes.
    /// History lasts while the canvas does: switching pages starts the page's canvas fresh.
    private let pageUndoManager = UndoManager()
    override var undoManager: UndoManager? { pageUndoManager }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let savedDrawing, !bounds.isEmpty {
            self.savedDrawing = nil
            isApplyingSavedDrawing = true
            drawing = savedDrawing
            isApplyingSavedDrawing = false
        }
        fitContentToInk()
        updatePaper()
    }

    /// The dotted paper. As the canvas's background color, PencilKit zoomed the dots inside the page but drew them at
    /// screen size around it, so the two grids slid against each other on a pinch and a seam showed where the page
    /// ended. This one layer covers exactly what is on screen and is laid out in page units, scaled by the zoom: the dots
    /// stay put under the ink at every zoom, everywhere.
    let paper = CALayer()

    /// Page units between dots.
    static let paperSpacing: CGFloat = 24

    func updatePaper() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if paper.superlayer == nil {
            // Clear, so PencilKit paints nothing of its own over or around the paper.
            backgroundColor = .clear
            isOpaque = false
            layer.insertSublayer(paper, at: 0)
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (canvas: NoteCanvasView, _: UITraitCollection) in canvas.updatePaper() }
        }
        guard !bounds.isEmpty else { return }
        let zoom = max(zoomScale, 0.01), side = Self.paperSpacing
        // The content is the page scaled from its origin, so page point p is at p × zoom. The layer starts on a whole
        // tile at or before the visible top-left and reaches a tile past the bottom-right.
        let first = CGPoint(x: (bounds.minX / zoom / side).rounded(.down) * side, y: (bounds.minY / zoom / side).rounded(.down) * side)
        paper.anchorPoint = .zero
        paper.bounds = CGRect(x: 0, y: 0, width: bounds.width / zoom + 2 * side, height: bounds.height / zoom + 2 * side)
        paper.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom))
        paper.position = CGPoint(x: first.x * zoom, y: first.y * zoom)
        paper.backgroundColor = UIColor.jibijiPaper.resolvedColor(with: traitCollection).cgColor
    }

    /// The total top inset wanted, counted from the canvas's top edge (see ``PencilCanvasView/topInset``).
    var topInset: CGFloat = 0 {
        didSet { if topInset != oldValue { applyTopInset() } }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        applyTopInset()
    }

    /// UIKit already adds the safe area (the status bar) on top of `contentInset`, so only the
    /// rest is set here. A page that was scrolled to the top stays at the top.
    private func applyTopInset() {
        let wasAtTop = contentOffset.y <= -pageInset.top + 0.5
        let inset = max(0, topInset - safeAreaInsets.top)
        guard contentInset.top != inset + roomForView.top else { return }
        contentInset.top = inset + roomForView.top
        verticalScrollIndicatorInsets.top = inset
        if wasAtTop {
            contentOffset.y = -pageInset.top
        }
        fitContentToInk()
    }

    /// Room added around the page so the view can stay wherever a pinch left it. A pinch moves the page with the
    /// fingers, past its edges too; at the end of the pinch UIKit would slide a page left past an edge back into place
    /// (zoomed out, back to the top-left corner). With this room, any place a pinch leaves the view is a place it may
    /// stay. Panning back toward the page takes the room away again, so a pan alone never leaves the page.
    private(set) var roomForView = UIEdgeInsets.zero

    /// The insets of the page itself, without ``roomForView``.
    var pageInset: UIEdgeInsets {
        let all = adjustedContentInset
        return UIEdgeInsets(top: all.top - roomForView.top, left: all.left - roomForView.left,
                            bottom: all.bottom - roomForView.bottom, right: all.right - roomForView.right)
    }

    /// Sets ``roomForView`` to what the view needs where it is now. While zooming the room follows the view; on a
    /// pan it can only shrink.
    func keepRoomForView(growing: Bool) {
        guard !bounds.isEmpty else { return }
        let page = pageInset
        let minX = -page.left, minY = -page.top
        let maxX = max(minX, contentSize.width - bounds.width + page.right)
        let maxY = max(minY, contentSize.height - bounds.height + page.bottom)
        let offset = contentOffset
        var needed = UIEdgeInsets(top: max(0, minY - offset.y).rounded(.up), left: max(0, minX - offset.x).rounded(.up),
                                  bottom: max(0, offset.y - maxY).rounded(.up), right: max(0, offset.x - maxX).rounded(.up))
        if !growing {
            needed = UIEdgeInsets(top: min(needed.top, roomForView.top), left: min(needed.left, roomForView.left),
                                  bottom: min(needed.bottom, roomForView.bottom), right: min(needed.right, roomForView.right))
        }
        guard needed != roomForView else { return }
        let base = UIEdgeInsets(top: contentInset.top - roomForView.top, left: contentInset.left - roomForView.left,
                                bottom: contentInset.bottom - roomForView.bottom, right: contentInset.right - roomForView.right)
        roomForView = needed
        contentInset = UIEdgeInsets(top: base.top + needed.top, left: base.left + needed.left,
                                    bottom: base.bottom + needed.bottom, right: base.right + needed.right)
        // Setting the inset must not move the view.
        if contentOffset != offset { contentOffset = offset }
    }

    /// Lowest page y used by suggestion/accepted-note chips (0 when none).
    var noteBottom: CGFloat = 0 {
        didSet { if noteBottom != oldValue { fitContentToInk() } }
    }

    /// Space kept to the right of ink that runs past the right edge.
    static let trailingInkMargin: CGFloat = 32
    /// The tool bar floats over about the last 90 pt of the page, so the lowest ink
    /// must be able to scroll at least this far above the bottom edge to be seen.
    static let paletteClearance: CGFloat = 128

    /// Makes the scrollable area cover all of the ink, so strokes written in a larger window
    /// (e.g. portrait before rotating to landscape) stay reachable, including ink that would
    /// otherwise sit under the tool palette. A page whose ink is already in view doesn't scroll.
    func fitContentToInk(ignoringZoomState: Bool = false) {
        guard !bounds.isEmpty else { return }
        // The page at zoom 1 is as big as the visible area. Ink and notes are in page units; the scroll
        // view's contentSize is in screen units (page units times the zoom). The tool-bar clearance is a
        // fixed distance on screen, so it is added after scaling.
        let zoom = max(zoomScale, 0.01)
        let page = bounds.inset(by: pageInset).size
        // Zoomed out, the page grows to fill the screen: PencilKit only takes ink inside the content, and outside it the
        // paper's dots would be drawn at another scale (a visible seam where the zoom-1 page ended).
        var pageWidth = page.width / min(zoom, 1)
        var height = max(page.height * zoom, page.height)
        if !drawing.strokes.isEmpty {
            let ink = drawing.bounds
            if ink.maxX > pageWidth {
                pageWidth = ink.maxX + Self.trailingInkMargin
            }
            // Notes sit below their ink, so they must be scrollable above the palette too.
            height = max(height, max(ink.maxY, noteBottom) * zoom + Self.paletteClearance)
        }
        var size = CGSize(width: pageWidth * zoom, height: height)
        // The page never shrinks out from under what is on screen. A pinch leaves the view wherever the fingers took it;
        // fitting the page to its ink afterwards must not then pull the view back inside a smaller page, which is a
        // visible jump after every zoom. Once the view moves back, the page shrinks to fit again. It never grows either:
        // pulled past its end (the bounce), the view shows more than the page has, and growing to match would let it be
        // pulled further each time, without end.
        let inset = pageInset
        if contentOffset.x > -inset.left + 0.5 {
            size.width = max(size.width, min(contentSize.width, contentOffset.x + bounds.width - inset.right))
        }
        if contentOffset.y > -inset.top + 0.5 {
            size.height = max(size.height, min(contentSize.height, contentOffset.y + bounds.height - inset.bottom))
        }
        if contentSize != size, ignoringZoomState || (!isZooming && !isZoomBouncing) {
            contentSize = size
        }
    }

    /// Pinch to zoom and a finger to pan are PencilKit's own scroll-view gestures; with Pencil-only
    /// ink they never compete with drawing.
    func configureViewport() {
        minimumZoomScale = Self.zoomRange.lowerBound
        maximumZoomScale = Self.zoomRange.upperBound
        bouncesZoom = true
        panGestureRecognizer.minimumNumberOfTouches = 1
        pinchGestureRecognizer?.isEnabled = true
    }

    /// How far the page can be zoomed. 1 is the page at its natural size.
    static let zoomRange: ClosedRange<CGFloat> = 0.5...4

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        // First responder, so hardware-keyboard Undo/Redo reach this page's history. At launch
        // (and right after a menu closes) the window may not be key yet, and
        // becomeFirstResponder() then silently fails; retry once the transition has finished.
        if !becomeFirstResponder() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil, !self.isFirstResponder else { return }
                self.becomeFirstResponder()
            }
        }
    }
}
