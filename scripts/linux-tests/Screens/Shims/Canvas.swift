// UIKit's scroll view and Pencil, PencilKit's canvas and tools, and Core Animation's layer, as far as the page canvas and its
// tests use them. Declarations only: nothing here draws, scrolls or zooms.
import PencilKit
import SwiftUI

@MainActor class UndoManager: NSObject {
    var canUndo: Bool { fatalError() }
    var canRedo: Bool { fatalError() }
    func undo() {}
    func redo() {}
    func beginUndoGrouping() {}
    func endUndoGrouping() {}
    func setActionName(_ name: String) {}
    func registerUndo<T: AnyObject>(withTarget target: T, handler: @escaping @MainActor @Sendable (T) -> Void) {}
}
extension NSNotification.Name {
    static let NSUndoManagerCheckpoint = Self("a"), NSUndoManagerDidCloseUndoGroup = Self("b")
    static let NSUndoManagerDidUndoChange = Self("c"), NSUndoManagerDidRedoChange = Self("d")
}

class CGColor {}
extension UIColor {
    convenience init(_ color: Color) { fatalError() }
    var cgColor: CGColor { fatalError() }
    static var label: UIColor { .black }
    @discardableResult func getWhite(_ white: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool { false }
}

class CALayer: NSObject {
    override init() {}
    var superlayer: CALayer? { fatalError() }
    var bounds = CGRect.zero, frame = CGRect.zero, position = CGPoint.zero, anchorPoint = CGPoint.zero
    var backgroundColor: CGColor?
    func insertSublayer(_ layer: CALayer, at index: UInt32) {}
    func setAffineTransform(_ m: CGAffineTransform) {}
    func convert(_ p: CGPoint, to l: CALayer?) -> CGPoint { p }
}
class CATransaction: NSObject {
    class func begin() {}
    class func commit() {}
    class func setDisableActions(_ flag: Bool) {}
}

protocol UITraitDefinition {}
struct UITraitUserInterfaceStyle: UITraitDefinition {}
protocol UITraitChangeRegistration {}
@MainActor protocol UITraitEnvironment: NSObjectProtocol { var traitCollection: UITraitCollection { get } }
@MainActor protocol UITraitChangeObservable: UITraitEnvironment {}
struct Registration: UITraitChangeRegistration {}
extension UITraitChangeObservable {
    @discardableResult
    func registerForTraitChanges(_ traits: [any UITraitDefinition.Type], handler: @escaping (Self, UITraitCollection) -> Void) -> any UITraitChangeRegistration { Registration() }
}

@MainActor class UIResponder: NSObject {
    var undoManager: UndoManager? { fatalError() }
    var isFirstResponder: Bool { fatalError() }
    @discardableResult func becomeFirstResponder() -> Bool { false }
    @discardableResult func resignFirstResponder() -> Bool { false }
}
@MainActor protocol UIInteraction: NSObjectProtocol {}
class UIView: UIResponder, UITraitChangeObservable {
    override init() {}
    init(frame: CGRect) {}
    var traitCollection: UITraitCollection { fatalError() }
    var frame = CGRect.zero, bounds = CGRect.zero
    var isHidden = false, isOpaque = true
    var backgroundColor: UIColor?
    var accessibilityIdentifier: String?
    var layer: CALayer { fatalError() }
    var window: UIWindow? { fatalError() }
    var safeAreaInsets: UIEdgeInsets { .zero }
    func safeAreaInsetsDidChange() {}
    func layoutSubviews() {}
    func layoutIfNeeded() {}
    func didMoveToWindow() {}
    func addSubview(_ view: UIView) {}
    func addInteraction(_ interaction: any UIInteraction) {}
}
class UIScene: UIResponder {}
class UIWindowScene: UIScene {}
class UIWindow: UIView { init(windowScene: UIWindowScene) { super.init() } }
class UIApplication: UIResponder {
    class var shared: UIApplication { fatalError() }
    var connectedScenes: Set<UIScene> { [] }
}
struct UIEdgeInsets: Equatable { var top: CGFloat, left: CGFloat, bottom: CGFloat, right: CGFloat; static let zero = Self(top: 0, left: 0, bottom: 0, right: 0) }
extension CGRect { func inset(by insets: UIEdgeInsets) -> CGRect { self } }

@MainActor class UIGestureRecognizer: NSObject { var isEnabled = true }
class UIPanGestureRecognizer: UIGestureRecognizer { var minimumNumberOfTouches = 1 }
class UIPinchGestureRecognizer: UIGestureRecognizer {}
@MainActor protocol UIScrollViewDelegate: NSObjectProtocol {}
class UIScrollView: UIView {
    var contentOffset = CGPoint.zero, contentSize = CGSize.zero
    var contentInset = UIEdgeInsets.zero, verticalScrollIndicatorInsets = UIEdgeInsets.zero
    var adjustedContentInset: UIEdgeInsets { .zero }
    var alwaysBounceVertical = false, bouncesZoom = true
    var zoomScale: CGFloat = 1, minimumZoomScale: CGFloat = 1, maximumZoomScale: CGFloat = 1
    var isZooming: Bool { false }
    var isZoomBouncing: Bool { false }
    var panGestureRecognizer: UIPanGestureRecognizer { fatalError() }
    var pinchGestureRecognizer: UIPinchGestureRecognizer? { nil }
    func setZoomScale(_ scale: CGFloat, animated: Bool) {}
}

enum UIPencilPreferredAction { case ignore, switchEraser, switchPrevious, showColorPalette, showInkAttributes, showContextualPalette, runSystemShortcut }
@MainActor struct UIPencilHoverPose { var location: CGPoint }
@MainActor protocol UIPencilInteractionDelegate: NSObjectProtocol {
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze)
}
class UIPencilInteraction: NSObject, UIInteraction {
    init(delegate: any UIPencilInteractionDelegate) {}
    class var preferredTapAction: UIPencilPreferredAction { .ignore }
    class var preferredSqueezeAction: UIPencilPreferredAction { .ignore }
    class var prefersPencilOnlyDrawing: Bool { true }
    enum Phase { case began, changed, ended, cancelled }
    struct Tap { var hoverPose: UIPencilHoverPose? }
    struct Squeeze { var phase: Phase; var hoverPose: UIPencilHoverPose? }
}

protocol PKTool {}
struct PKInkingTool: PKTool {
    enum InkType { case pen, monoline, marker }
    init(_ type: InkType, color: UIColor = .black, width: CGFloat? = nil) {}
}
struct PKEraserTool: PKTool {
    enum EraserType { case vector, bitmap, fixedWidthBitmap }
    init(_ type: EraserType) {}
    init(_ type: EraserType, width: CGFloat) {}
}
struct PKLassoTool: PKTool {}
enum PKCanvasViewDrawingPolicy { case `default`, anyInput, pencilOnly }
@MainActor protocol PKCanvasViewDelegate: UIScrollViewDelegate { func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) }
// The requirement is optional in PencilKit, so it is called with `?`.
extension PKCanvasViewDelegate { var canvasViewDrawingDidChange: ((PKCanvasView) -> Void)? { nil } }
class PKCanvasView: UIScrollView {
    // Apple narrows the scroll view's own `delegate` to this type, which Swift classes can't do; so only the canvas has one.
    weak var delegate: (any PKCanvasViewDelegate)?
    var drawing = PKDrawing()
    var tool: any PKTool = PKLassoTool()
    var drawingPolicy = PKCanvasViewDrawingPolicy.default
}

@MainActor protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ view: UIViewType, context: Context)
    static func dismantleUIView(_ view: UIViewType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
}
extension UIViewRepresentable { var body: Never { fatalError() } }
@MainActor struct UIViewRepresentableContext<R: UIViewRepresentable> { let coordinator: R.Coordinator }
