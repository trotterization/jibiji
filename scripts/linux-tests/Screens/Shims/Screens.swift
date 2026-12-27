// The parts the screens use that belong to UIKit, PencilKit's canvas, or files that aren't checked here.
import PencilKit
import SwiftUI

extension UIColor {
    convenience init(_ dynamic: @escaping (Traits) -> UIColor) { fatalError() }
    static let systemBackground = UIColor.white
    static func resolved() {}
    func resolvedColor(with: UITraitCollection) -> UIColor { self }
    convenience init(patternImage: UIImage) { fatalError() }
}
struct Traits { var userInterfaceStyle: UIUserInterfaceStyle }
final class UIPasteboard { nonisolated(unsafe) static let general = UIPasteboard(); var string: String? }

@MainActor @Observable final class CanvasController {
    var inkIsPencilOnly = true
    var zoomScale: CGFloat = 1
    var isFocused = true
    var tools = Tools()
    struct Tools { var quickPalette: CGPoint? }
    func focus() {}
    var canUndo = false
    var canRedo = false
    func visibleRect(forPageRect: CGRect) -> CGRect { .zero }
    func applyDrawing(_: PKDrawing, actionName: String = "") {}
    func resignFocus() {}
}
struct InkToolBar: View { enum Style { case bar, quick }; let controller: CanvasController; var style = Style.bar; var body: some View { EmptyView() } }
struct PencilCanvasView: View {
    let initialDrawing: PKDrawing
    let controller: CanvasController
    var startsWithPenWithoutSavingTools = false
    var noteBottom: CGFloat = 0
    var topInset: CGFloat = 0
    let onDrawingChange: @MainActor (PKDrawing) -> Void
    var body: some View { EmptyView() }
}
struct NotebookCoverView: View { var isStill = false; let open: () -> Void; var body: some View { EmptyView() } }
struct RecognitionCheckView: View { let drawing: PKDrawing; var body: some View { EmptyView() } }

extension UIGraphicsImageRenderer { convenience init(size: CGSize) { self.init(size: size, format: UIGraphicsImageRendererFormat()) } }
extension UIGraphicsImageRendererContext { struct Drawing { func fillEllipse(in: CGRect) {} }; var cgContext: Drawing { Drawing() } }
extension BuildStamp { @MainActor static var label: some View { EmptyView() } }
