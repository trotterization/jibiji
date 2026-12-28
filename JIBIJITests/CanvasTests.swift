import PencilKit
import Testing
import UIKit
@testable import JIBIJI

/// The PencilKit canvas hosted in a real window, the way the app shows it.
@MainActor
@Suite("Canvas")
struct CanvasTests {
    @MainActor
    final class ChangeLog {
        var drawings: [PKDrawing] = []
    }

    /// Creates the canvas at zero size (as SwiftUI does), puts it in a window, then lays it out at `size`.
    private func hostedCanvas(size: CGSize, saved: PKDrawing, log: ChangeLog) throws
        -> (canvas: NoteCanvasView, coordinator: PencilCanvasView.Coordinator, window: UIWindow) {
        let coordinator = PencilCanvasView.Coordinator()
        coordinator.onDrawingChange = { log.drawings.append($0) }
        let canvas = NoteCanvasView()
        canvas.savedDrawing = saved
        canvas.delegate = coordinator

        // Unit tests run inside the app, so its window scene is available to host the canvas.
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.isHidden = false
        window.addSubview(canvas)
        canvas.frame = window.bounds
        canvas.layoutIfNeeded()
        return (canvas, coordinator, window)
    }

    @Test func openingASavedPageShowsItWithoutCountingAsAnEdit() async throws {
        let log = ChangeLog()
        let saved = SyntheticInk.drawing(writing: "大人")
        let hosted = try hostedCanvas(size: CGSize(width: 820, height: 1100), saved: saved, log: log)

        #expect(hosted.canvas.drawing == saved)
        #expect(hosted.canvas.savedDrawing == nil)
        // Give any late delegate callback time to arrive.
        try await Task.sleep(for: .milliseconds(300))
        #expect(log.drawings.isEmpty)

        // A real change still reaches the page model.
        hosted.canvas.drawing = SyntheticInk.drawing(writing: "大人十")
        try await Task.sleep(for: .milliseconds(100))
        #expect(log.drawings.count == 1)
        #expect(log.drawings.last?.strokes.count == 7)
        withExtendedLifetime(hosted) {}
    }

    @Test func eachCanvasHasItsOwnUndoHistory() throws {
        let one = try hostedCanvas(size: CGSize(width: 820, height: 1100), saved: PKDrawing(), log: ChangeLog())
        let two = try hostedCanvas(size: CGSize(width: 820, height: 1100), saved: PKDrawing(), log: ChangeLog())

        let oneUndo = try #require(one.canvas.undoManager)
        let twoUndo = try #require(two.canvas.undoManager)
        #expect(oneUndo !== twoUndo)
        #expect(oneUndo !== one.window.undoManager)

        oneUndo.registerUndo(withTarget: one.canvas) { _ in }
        #expect(oneUndo.canUndo)
        #expect(!twoUndo.canUndo)
        withExtendedLifetime((one, two)) {}
    }

    @Test func dismantlingACanvasStopsItsCallbacks() async throws {
        let log = ChangeLog()
        let hosted = try hostedCanvas(size: CGSize(width: 820, height: 1100), saved: PKDrawing(), log: log)

        PencilCanvasView.dismantleUIView(hosted.canvas, coordinator: hosted.coordinator)
        hosted.canvas.delegate = hosted.coordinator // even if a delegate call still arrived
        hosted.canvas.drawing = SyntheticInk.drawing(writing: "一")
        try await Task.sleep(for: .milliseconds(100))

        #expect(log.drawings.isEmpty)
        withExtendedLifetime(hosted) {}
    }

    @Test func inkThatFitsDoesNotScroll() throws {
        // Includes ink right up to the right edge, which must not make the page slide sideways.
        let ink = PKDrawing(strokes: SyntheticInk.drawing(writing: "大").strokes
            + SyntheticInk.drawing(writing: "一", origin: CGPoint(x: 700, y: 400), glyphSize: 112).strokes)
        let hosted = try hostedCanvas(size: CGSize(width: 820, height: 1100), saved: ink, log: ChangeLog())
        let visible = hosted.canvas.bounds.inset(by: hosted.canvas.adjustedContentInset).size

        #expect(ink.bounds.maxX > visible.width - NoteCanvasView.trailingInkMargin)
        #expect(hosted.canvas.contentSize == visible)
        withExtendedLifetime(hosted) {}
    }

    @Test func inkWrittenInALargerWindowStaysReachable() throws {
        // Written in portrait near the bottom right, reopened in a shorter, narrower window.
        let saved = SyntheticInk.drawing(writing: "大", origin: CGPoint(x: 1000, y: 1000))
        let hosted = try hostedCanvas(size: CGSize(width: 820, height: 700), saved: saved, log: ChangeLog())

        #expect(hosted.canvas.contentSize.width >= saved.bounds.maxX)
        #expect(hosted.canvas.contentSize.height >= saved.bounds.maxY)
        withExtendedLifetime(hosted) {}
    }

    @Test func lowestInkCanScrollClearOfTheToolPalette() throws {
        // A last line written just above the palette in portrait, reopened in landscape.
        let saved = SyntheticInk.drawing(writing: "十", origin: CGPoint(x: 100, y: 850))
        let hosted = try hostedCanvas(size: CGSize(width: 1180, height: 734), saved: saved, log: ChangeLog())

        // At maximum scroll, the ink's bottom must sit above the strip the palette covers.
        #expect(hosted.canvas.contentSize.height - saved.bounds.maxY >= NoteCanvasView.paletteClearance)
        withExtendedLifetime(hosted) {}
    }

    @Test func scrollableAreaGrowsWhenInkIsAddedPastTheEdge() async throws {
        let hosted = try hostedCanvas(size: CGSize(width: 820, height: 700), saved: PKDrawing(), log: ChangeLog())
        let farInk = SyntheticInk.drawing(writing: "十", origin: CGPoint(x: 100, y: 900))

        hosted.canvas.drawing = farInk
        try await Task.sleep(for: .milliseconds(100))

        #expect(hosted.canvas.contentSize.height >= farInk.bounds.maxY)
        withExtendedLifetime(hosted) {}
    }

    // MARK: - Whiteboard zoom and pan

    private func zoomable(_ log: ChangeLog = ChangeLog(), saved: PKDrawing = SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 200)))
        throws -> (canvas: NoteCanvasView, coordinator: PencilCanvasView.Coordinator, controller: CanvasController, window: UIWindow) {
        let hosted = try hostedCanvas(size: CGSize(width: 820, height: 1100), saved: saved, log: log)
        hosted.canvas.configureViewport()
        let controller = CanvasController()
        controller.canvasView = hosted.canvas
        hosted.coordinator.controller = controller
        return (hosted.canvas, hosted.coordinator, controller, hosted.window)
    }

    @Test func pinchRangeIsConfiguredAndClamped() throws {
        let z = try zoomable()
        #expect(z.canvas.minimumZoomScale == 0.5 && z.canvas.maximumZoomScale == 4)
        z.canvas.setZoomScale(10, animated: false)
        #expect(z.canvas.zoomScale <= 4)
        z.canvas.setZoomScale(0.1, animated: false)
        #expect(z.canvas.zoomScale >= 0.5)
        withExtendedLifetime(z) {}
    }

    @Test func fingerPansAndPinchesWhileInkIsPencilOnly() throws {
        let z = try zoomable()
        z.controller.inkIsPencilOnly = true
        z.controller.applyTools()
        #expect(z.canvas.drawingPolicy == .pencilOnly)
        #expect(z.canvas.panGestureRecognizer.minimumNumberOfTouches == 1)
        #expect(z.canvas.pinchGestureRecognizer?.isEnabled == true)
        // The opt-in "draw with finger" and disposable test notebooks keep finger ink.
        z.controller.tools.allowsFingerDrawing = true
        z.controller.applyTools()
        #expect(z.canvas.drawingPolicy == .anyInput)
        z.controller.tools.allowsFingerDrawing = false
        z.controller.inkIsPencilOnly = false
        z.controller.applyTools()
        #expect(z.canvas.drawingPolicy == .anyInput)
        withExtendedLifetime(z) {}
    }

    @Test func zoomingAndPanningNeverChangeInkOrCountAsEdits() async throws {
        let log = ChangeLog()
        let saved = SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 200))
        let z = try zoomable(log, saved: saved)
        try await Task.sleep(for: .milliseconds(100))
        log.drawings.removeAll()
        z.canvas.setZoomScale(2.5, animated: false)
        z.canvas.contentOffset = CGPoint(x: 120, y: 90)
        z.coordinator.scrollViewDidZoom(z.canvas)
        z.coordinator.scrollViewDidEndZooming(z.canvas, with: nil, atScale: 2.5)
        z.canvas.setZoomScale(1, animated: false)
        z.coordinator.scrollViewDidEndZooming(z.canvas, with: nil, atScale: 1)
        try await Task.sleep(for: .milliseconds(150))
        #expect(z.canvas.drawing == saved)
        #expect(log.drawings.isEmpty)
        // Ink coordinates are page coordinates whatever the zoom: the saved data is identical.
        z.canvas.setZoomScale(3, animated: false)
        #expect(z.canvas.drawing.dataRepresentation() == saved.dataRepresentation())
        withExtendedLifetime(z) {}
    }

    @Test func overlaysFollowZoomAndPan() throws {
        let z = try zoomable()
        z.canvas.setZoomScale(2, animated: false)
        z.canvas.contentOffset = CGPoint(x: 30, y: 50)
        z.coordinator.scrollViewDidZoom(z.canvas)
        let page = CGRect(x: 100, y: 200, width: 60, height: 40)
        let visible = z.controller.visibleRect(forPageRect: page)
        #expect(visible == CGRect(x: 100 * 2 - z.canvas.contentOffset.x, y: 200 * 2 - z.canvas.contentOffset.y, width: 120, height: 80))
        #expect(z.controller.zoomScale == 2)
        withExtendedLifetime(z) {}
    }

    @Test func scrollableAreaScalesWithZoomSoAllInkStaysReachable() throws {
        let tall = SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 1500))
        let z = try zoomable(saved: tall)
        z.canvas.fitContentToInk()
        let natural = z.canvas.contentSize
        z.canvas.setZoomScale(2, animated: false)
        z.canvas.fitContentToInk()
        // The page doubles in size on screen. The tool-bar clearance is a fixed 128 screen points, so it
        // doesn't double: height = 2 x lowest ink + 128.
        #expect(abs(z.canvas.contentSize.height - (tall.bounds.maxY * 2 + NoteCanvasView.paletteClearance)) < 1)
        #expect(z.canvas.contentSize.height > natural.height)
        withExtendedLifetime(z) {}
    }

    @Test(arguments: [2.0, 4.0, 0.5])
    func shortPageStaysScrollableAtEveryZoom(zoom: Double) throws {
        let z = try zoomable(saved: SyntheticInk.drawing(writing: "大", origin: CGPoint(x: 100, y: 200)))
        z.canvas.setZoomScale(CGFloat(zoom), animated: false)
        // A sentinel size, so only the fit can produce the expected one.
        z.canvas.contentSize = CGSize(width: 1, height: 1)
        z.coordinator.scrollViewDidEndZooming(z.canvas, with: nil, atScale: CGFloat(zoom))
        let page = z.canvas.bounds.inset(by: z.canvas.adjustedContentInset).size
        // The whole zoomed page can be reached by panning, not just the part that fits the screen. Zoomed out, the page
        // fills the screen (#32): ink can go anywhere that is visible, and no edge of a smaller page shows.
        let onScreen = CGFloat(max(zoom, 1))
        #expect(abs(z.canvas.contentSize.width - page.width * onScreen) < 1)
        // PencilKit itself keeps contentSize at least the canvas size times the zoom, so height lies between.
        #expect(z.canvas.contentSize.height >= page.height * onScreen - 1)
        #expect(z.canvas.contentSize.height <= z.canvas.bounds.height * onScreen + 1)
        if zoom > 1 {
            #expect(z.canvas.contentSize.width > page.width && z.canvas.contentSize.height > page.height)
            z.canvas.contentOffset = CGPoint(x: z.canvas.contentSize.width - page.width, y: z.canvas.contentSize.height - page.height)
            #expect(z.canvas.contentOffset.x > 0 && z.canvas.contentOffset.y > 0)
        }
        withExtendedLifetime(z) {}
    }

    @Test func zoomedOutTheWholeVisiblePageTakesInkAndSurvivesReopen() throws {
        let z = try zoomable(saved: SyntheticInk.drawing(writing: "大", origin: CGPoint(x: 100, y: 200)))
        z.canvas.setZoomScale(0.5, animated: false)
        z.coordinator.scrollViewDidEndZooming(z.canvas, with: nil, atScale: 0.5)
        let visible = z.canvas.bounds.inset(by: z.canvas.adjustedContentInset).size
        #expect(z.canvas.contentSize.width >= visible.width - 1 && z.canvas.contentSize.height >= visible.height - 1)
        // A stroke in the far corner of what is on screen, in page units (twice the zoom-1 page): it is inside the page.
        let corner = CGPoint(x: visible.width / 0.5 - 40, y: visible.height / 0.5 - 40)
        let stroke = SyntheticInk.drawing(writing: "十", origin: corner, glyphSize: 30).strokes
        let written = PKDrawing(strokes: z.canvas.drawing.strokes + stroke)
        z.canvas.setModelDrawing(written)
        #expect(written.bounds.maxX * 0.5 <= z.canvas.contentSize.width + 1)
        #expect(written.bounds.maxY * 0.5 <= z.canvas.contentSize.height + 1)
        let reopened = try PKDrawing(data: written.dataRepresentation())
        #expect(reopened.strokes.count == written.strokes.count)
        withExtendedLifetime(z) {}
    }

    /// iPad: pinching made the dots inside the page and around it scale apart, with a seam where the zoom-1 page ended.
    /// There is now one grid. At every zoom and scroll it covers all that is on screen, and each dot stays at the same page
    /// point, so it moves exactly with the ink.
    @Test func theDotsCoverTheScreenAndStayUnderTheInkAtEveryZoom() throws {
        let z = try zoomable()
        #expect(z.canvas.backgroundColor == .clear, "a patterned background would be zoomed by PencilKit only inside the page")
        let side = NoteCanvasView.paperSpacing
        for (zoom, offset) in [(1.0, CGPoint.zero), (0.5, .zero), (0.5, CGPoint(x: 37, y: 91)), (0.73, CGPoint(x: 5, y: 413)),
                               (2.4, CGPoint(x: 611, y: 290)), (4.0, CGPoint(x: 1501, y: 977))] {
            z.canvas.setZoomScale(zoom, animated: false)
            z.coordinator.scrollViewDidEndZooming(z.canvas, with: nil, atScale: zoom)
            z.canvas.contentOffset = offset
            z.coordinator.scrollViewDidScroll(z.canvas)
            let paper = z.canvas.paper
            #expect(paper.frame.contains(z.canvas.bounds), "zoom \(zoom): the dots cover the screen")
            // A dot near the middle of the screen, in page units, and where the paper draws it.
            let middle = CGPoint(x: z.canvas.bounds.midX / zoom, y: z.canvas.bounds.midY / zoom)
            let dot = CGPoint(x: (middle.x / side).rounded(.down) * side + side / 2, y: (middle.y / side).rounded(.down) * side + side / 2)
            let origin = CGPoint(x: paper.position.x / zoom, y: paper.position.y / zoom)
            let local = CGPoint(x: dot.x - origin.x, y: dot.y - origin.y)
            #expect(abs(local.x.truncatingRemainder(dividingBy: side) - side / 2) < 0.01
                    && abs(local.y.truncatingRemainder(dividingBy: side) - side / 2) < 0.01, "zoom \(zoom): the paper starts on a whole tile")
            let onCanvas = paper.convert(local, to: z.canvas.layer)
            #expect(abs(onCanvas.x - dot.x * zoom) < 0.01 && abs(onCanvas.y - dot.y * zoom) < 0.01, "zoom \(zoom): the dot sits where the ink's page point is")
        }
        withExtendedLifetime(z) {}
    }

    /// iPad: after a pinch the view jumped instead of staying where the fingers left it. During the pinch the scroll
    /// area is larger than the fitted page (PencilKit scales it, clearance and all); refitting it when the zoom ended
    /// pulled a view near the right or bottom edge back inside.
    @Test(arguments: [1.0, 2.0, 3.5])
    func theViewStaysWhereThePinchLeftIt(zoom: Double) throws {
        let z = try zoomable(saved: SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 900)))
        let scale = CGFloat(zoom)
        z.canvas.setZoomScale(scale, animated: false)
        // The scroll area as the pinch left it, larger than the fitted page, with the view at its far corner.
        let pinched = CGSize(width: z.canvas.bounds.width * scale + 300, height: (900 + 200) * scale + NoteCanvasView.paletteClearance * scale)
        z.canvas.contentSize = pinched
        let inset = z.canvas.adjustedContentInset
        let corner = CGPoint(x: pinched.width - z.canvas.bounds.width + inset.right, y: pinched.height - z.canvas.bounds.height + inset.bottom)
        z.canvas.contentOffset = corner
        z.coordinator.scrollViewDidEndZooming(z.canvas, with: nil, atScale: scale)
        z.canvas.layoutIfNeeded()
        #expect(abs(z.canvas.contentOffset.x - corner.x) < 0.5 && abs(z.canvas.contentOffset.y - corner.y) < 0.5,
                "moved from \(corner) to \(z.canvas.contentOffset)")
        // Back at the top-left, the page fits its ink again.
        z.canvas.contentOffset = CGPoint(x: -inset.left, y: -inset.top)
        z.canvas.fitContentToInk()
        let page = z.canvas.bounds.inset(by: inset).size
        #expect(abs(z.canvas.contentSize.width - page.width * scale) < 1)
        withExtendedLifetime(z) {}
    }

    /// iPad: zoomed out, a pinch that left the page away from the top-left corner slid it back there when the pinch
    /// ended. The page now keeps wherever the pinch left it, past any edge, and panning back takes that room away.
    @Test(arguments: [(0.5, -300.0, -280.0), (0.8, -40.0, 200.0), (1.5, 500.0, -120.0)])
    func aPinchLeavesThePageWhereverTheFingersPutIt(zoom: Double, x: Double, y: Double) throws {
        let z = try zoomable(saved: SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 300)))
        let unzoomed = z.canvas.adjustedContentInset
        z.canvas.setZoomScale(CGFloat(zoom), animated: false)
        z.canvas.fitContentToInk()
        // UIKit adds the safe area to an axis only once the page scrolls along it, so the zoom can change the insets.
        let inset = z.canvas.adjustedContentInset
        // Where the fingers took the page, measured from its top-left resting place.
        let pinched = CGPoint(x: -inset.left + x, y: -inset.top + y)
        z.canvas.contentOffset = pinched
        z.coordinator.scrollViewDidZoom(z.canvas)
        z.coordinator.scrollViewDidEndZooming(z.canvas, with: nil, atScale: CGFloat(zoom))
        z.canvas.layoutIfNeeded()
        #expect(abs(z.canvas.contentOffset.x - pinched.x) < 0.5 && abs(z.canvas.contentOffset.y - pinched.y) < 0.5,
                "moved from \(pinched) to \(z.canvas.contentOffset)")
        // UIKit keeps a view inside its scrollable area: the place the pinch left must be inside it.
        let all = z.canvas.adjustedContentInset
        #expect(pinched.x >= -all.left - 0.5 && pinched.y >= -all.top - 0.5)
        #expect(pinched.x <= max(-all.left, z.canvas.contentSize.width - z.canvas.bounds.width + all.right) + 0.5)
        #expect(pinched.y <= max(-all.top, z.canvas.contentSize.height - z.canvas.bounds.height + all.bottom) + 0.5)
        // The page's own insets are unchanged; the room is only around it.
        #expect(z.canvas.pageInset == inset, "unzoomed \(unzoomed), zoomed \(inset), page now \(z.canvas.pageInset), room \(z.canvas.roomForView)")

        // Panning back to the top-left takes the room away.
        z.canvas.contentOffset = CGPoint(x: -inset.left, y: -inset.top)
        z.coordinator.scrollViewDidScroll(z.canvas)
        #expect(z.canvas.roomForView == .zero)
        #expect(z.canvas.adjustedContentInset == inset, "\(z.canvas.adjustedContentInset) vs \(inset)")
        withExtendedLifetime(z) {}
    }

    /// A pan alone never makes room: pulled past the edge, the page springs back as before.
    @Test func aPanAloneNeverLeavesThePage() throws {
        let z = try zoomable(saved: SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 300)))
        let inset = z.canvas.adjustedContentInset
        z.canvas.contentOffset = CGPoint(x: -inset.left - 120, y: -inset.top - 90)
        z.coordinator.scrollViewDidScroll(z.canvas)
        #expect(z.canvas.roomForView == .zero)
        withExtendedLifetime(z) {}
    }

    /// The page is laid out again on every scroll. Pulled past its end, it must not grow by the pull, or it never ends.
    @Test(arguments: [1.0, 2.0])
    func pullingPastTheEndDoesNotMakeThePageLonger(zoom: Double) throws {
        let z = try zoomable(saved: SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 1500)))
        z.canvas.setZoomScale(CGFloat(zoom), animated: false)
        z.canvas.fitContentToInk()
        let fitted = z.canvas.contentSize
        let inset = z.canvas.adjustedContentInset
        for _ in 0..<5 {
            z.canvas.contentOffset = CGPoint(x: z.canvas.contentSize.width - z.canvas.bounds.width + inset.right + 80,
                                             y: z.canvas.contentSize.height - z.canvas.bounds.height + inset.bottom + 120)
            z.canvas.fitContentToInk()
        }
        #expect(abs(z.canvas.contentSize.width - fitted.width) < 1 && abs(z.canvas.contentSize.height - fitted.height) < 1,
                "grew from \(fitted) to \(z.canvas.contentSize)")
        withExtendedLifetime(z) {}
    }

    @Test func switchingPagesResetsTheControllersViewport() throws {
        let one = try zoomable()
        one.canvas.setZoomScale(2, animated: false)
        one.canvas.contentOffset = CGPoint(x: 60, y: 80)
        one.coordinator.scrollViewDidZoom(one.canvas)
        #expect(one.controller.zoomScale == 2)
        let next = try hostedCanvas(size: CGSize(width: 820, height: 1100), saved: PKDrawing(), log: ChangeLog())
        one.controller.attach(next.canvas)
        #expect(one.controller.zoomScale == 1)
        #expect(one.controller.contentOffset == next.canvas.contentOffset)
        withExtendedLifetime((one, next)) {}
    }

    @Test func undoAndEraseStillWorkWhileZoomedAndSaveRoundTrips() throws {
        let original = SyntheticInk.drawing(writing: "大人十", origin: CGPoint(x: 100, y: 200))
        let z = try zoomable(saved: original)
        z.canvas.setZoomScale(2, animated: false)
        z.canvas.contentOffset = CGPoint(x: 40, y: 40)
        // An erase (as one native undoable edit) while zoomed.
        let erased = PKDrawing(strokes: Array(original.strokes.dropLast()))
        z.controller.applyDrawing(erased, actionName: "Erase")
        #expect(z.canvas.drawing.strokes.count == original.strokes.count - 1)
        z.controller.undo()
        #expect(z.canvas.drawing == original)
        z.controller.redo()
        #expect(z.canvas.drawing.strokes.count == original.strokes.count - 1)
        #expect(z.canvas.zoomScale == 2)
        // The saved page is the same ink at any zoom.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("zoom-save-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = NoteStore(directory: folder)
        try store.save(z.canvas.drawing, pageID: "page-1")
        #expect(try store.loadDrawing(pageID: "page-1") == z.canvas.drawing)
        withExtendedLifetime(z) {}
    }
}

@Suite("Native replacement undo", .serialized)
@MainActor
struct ReplacementCanvasTests {
    @Test func replacementIsOneNativeUndoStepAndRedoNotifiesThePage() async throws {
        let original = SyntheticInk.drawing(writing: "大")
        let replacement = try #require(CleanHandwriting.drawing(text: "牛", in: original.bounds))
        let coordinator = PencilCanvasView.Coordinator()
        var changes: [PKDrawing] = []
        coordinator.onDrawingChange = { changes.append($0) }
        let canvas = NoteCanvasView()
        canvas.savedDrawing = original
        canvas.delegate = coordinator
        let controller = CanvasController()
        controller.canvasView = canvas
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 820, height: 1100)
        window.addSubview(canvas); canvas.frame = window.bounds; window.isHidden = false
        canvas.layoutIfNeeded()
        let undo = try #require(canvas.undoManager)
        undo.beginUndoGrouping()
        controller.applyDrawing(replacement)
        undo.endUndoGrouping()
        #expect(PageFlashcards.digest(of: canvas.drawing) == PageFlashcards.digest(of: replacement))
        #expect(undo.canUndo)
        undo.undo()
        #expect(PageFlashcards.digest(of: canvas.drawing) == PageFlashcards.digest(of: original))
        #expect(undo.canRedo)
        undo.redo()
        #expect(PageFlashcards.digest(of: canvas.drawing) == PageFlashcards.digest(of: replacement))
        #expect(changes.count == 2)
        withExtendedLifetime((window, coordinator, controller)) {}
    }
}
