// Declarations only, for type-checking the app's screens where there is no SwiftUI. Nothing here draws or runs: a screen
// that passes has no misspelled names, missing arguments or wrong types on our side. It may still fail to build in Xcode.
@_exported import Foundation
@_exported import CoreGraphics
@_exported import Observation
@_exported import UniformTypeIdentifiers
@_exported import UIKit

func stub<T>() -> T { fatalError("declaration only") }

// MARK: - View and builders

@MainActor @preconcurrency public protocol View { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency var body: Body { get } }
extension Never: View { public typealias Body = Never; public var body: Never { return fatalError() } }
public protocol Leaf: View where Body == Never {}
extension Leaf { public var body: Never { return fatalError() } }
public struct EmptyView: Leaf { public init() {} }
public struct AnyLeaf: Leaf {}
public struct TupleView<each T: View>: Leaf {}
public struct Either<A: View, B: View>: Leaf {}
extension Optional: View where Wrapped: View { public typealias Body = Never; public var body: Never { return fatalError() } }

@resultBuilder public enum ViewBuilder {
    public static func buildExpression<V: View>(_ v: V) -> V { v }
    public static func buildBlock() -> EmptyView { stub() }
    public static func buildBlock<V: View>(_ v: V) -> V { v }
    public static func buildBlock<each V: View>(_ v: repeat each V) -> TupleView<repeat each V> { stub() }
    public static func buildIf<V: View>(_ v: V?) -> V? { v }
    public static func buildEither<A: View, B: View>(first: A) -> Either<A, B> { stub() }
    public static func buildEither<A: View, B: View>(second: B) -> Either<A, B> { stub() }
    public static func buildLimitedAvailability<V: View>(_ v: V) -> AnyLeaf { stub() }
}

@MainActor @preconcurrency public protocol ViewModifier { associatedtype Body: View; typealias Content = AnyLeaf; @ViewBuilder @MainActor @preconcurrency func body(content: Content) -> Body }

// MARK: - App

@MainActor @preconcurrency public protocol Scene {}
@MainActor @preconcurrency public protocol App { associatedtype Body: Scene; var body: Body { get }; init() }
extension App { public static func main() {} }
public struct WindowGroup<C: View>: Scene { public init(@ViewBuilder content: () -> C) {} }
extension Scene { public func onChange<V: Equatable>(of v: V, _ action: @escaping (V, V) -> Void) -> some Scene { self } }
public enum ScenePhase: Sendable { case active, inactive, background }

// MARK: - State

@MainActor @propertyWrapper public struct State<V> {
    public init(wrappedValue: V) {}
    public init(initialValue: V) {}
    public var wrappedValue: V { get { stub() } nonmutating set {} }
    public var projectedValue: Binding<V> { stub() }
}
extension State where V: ExpressibleByNilLiteral { public init() { self.init(wrappedValue: nil) } }
@propertyWrapper @dynamicMemberLookup public struct Binding<V> {
    public init(get: @escaping () -> V, set: @escaping (V) -> Void) {}
    public static func constant(_ v: V) -> Binding<V> { stub() }
    public var wrappedValue: V { get { stub() } nonmutating set {} }
    public var projectedValue: Binding<V> { self }
    public subscript<T>(dynamicMember k: WritableKeyPath<V, T>) -> Binding<T> { stub() }
}
@propertyWrapper @dynamicMemberLookup public struct Bindable<V: AnyObject> {
    public init(wrappedValue: V) {}
    public init(_ v: V) {}
    public var wrappedValue: V { stub() }
    public var projectedValue: Bindable<V> { self }
    public subscript<T>(dynamicMember k: ReferenceWritableKeyPath<V, T>) -> Binding<T> { stub() }
}
@MainActor @propertyWrapper public struct AppStorage<V> {
    public init(wrappedValue: V, _ key: String) where V: RawRepresentable {}
    public init(wrappedValue: V, _ key: String) where V == Bool {}
    public init(wrappedValue: V, _ key: String) where V == String {}
    public var wrappedValue: V { get { stub() } nonmutating set {} }
    public var projectedValue: Binding<V> { stub() }
}
@MainActor @propertyWrapper public struct Environment<V> { public init(_ k: KeyPath<EnvironmentValues, V>) {}; public var wrappedValue: V { stub() } }
@MainActor @propertyWrapper public struct FocusState<V: Hashable> {
    public init() where V == Bool {}
    public var wrappedValue: V { get { stub() } nonmutating set {} }
    public var projectedValue: Binding<V> { stub() }
}
@MainActor @propertyWrapper public struct Namespace { public struct ID: Hashable, Sendable {}; public init() {}; public var wrappedValue: ID { stub() } }
public struct DismissAction { @MainActor public func callAsFunction() {} }
public enum ColorScheme: Sendable { case light, dark }
public struct EnvironmentValues {
    public var scenePhase: ScenePhase { stub() }
    public var dismiss: DismissAction { stub() }
    public var isEnabled: Bool { stub() }
    public var accessibilityReduceMotion: Bool { stub() }
    public var colorScheme: ColorScheme { stub() }
    public var displayScale: CGFloat { stub() }
}

// MARK: - Drawing

public protocol ShapeStyle: Sendable {}
extension Color: Leaf {}
public struct Color: ShapeStyle, Hashable {
    public init(uiColor: UIColor) {}
    public init(red: Double, green: Double, blue: Double, opacity: Double = 1) {}
    public init(white: Double, opacity: Double = 1) {}
    public static let primary: Color = stub(), secondary: Color = stub(), black: Color = stub(), white: Color = stub(), clear: Color = stub(), red: Color = stub(), accentColor: Color = stub()
    public func opacity(_: Double) -> Color { self }
}
public struct HierarchicalShapeStyle: ShapeStyle {}
public struct Material: ShapeStyle { public static let ultraThinMaterial: Material = stub(), thinMaterial: Material = stub(), regularMaterial: Material = stub() }
extension ShapeStyle where Self == Color { public static var black: Color { stub() }; public static var white: Color { stub() }; public static var clear: Color { stub() }; public static var red: Color { stub() } }
extension ShapeStyle where Self == HierarchicalShapeStyle { public static var primary: HierarchicalShapeStyle { stub() }; public static var secondary: HierarchicalShapeStyle { stub() }; public static var tertiary: HierarchicalShapeStyle { stub() } }
extension ShapeStyle where Self == Material { public static var ultraThinMaterial: Material { stub() }; public static var regularMaterial: Material { stub() }; public static var thinMaterial: Material { stub() } }
public struct AnyShapeStyle: ShapeStyle { public init(_ s: some ShapeStyle) {} }
public struct Gradient { public init(colors: [Color]) {} }
extension LinearGradient: Leaf {}
public struct LinearGradient: ShapeStyle { public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {} }
public struct UnitPoint: Sendable { public init(x: CGFloat, y: CGFloat) {}
    public static let top: UnitPoint = stub(), bottom: UnitPoint = stub(), center: UnitPoint = stub(), leading: UnitPoint = stub(), trailing: UnitPoint = stub(), topLeading: UnitPoint = stub(), topTrailing: UnitPoint = stub(), bottomLeading: UnitPoint = stub(), bottomTrailing: UnitPoint = stub() }
public struct StrokeStyle: Sendable { public init(lineWidth: CGFloat = 1, lineCap: LineCap = .butt, lineJoin: LineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {}
    public enum LineCap: Sendable { case butt, round, square }; public enum LineJoin: Sendable { case miter, round, bevel } }
public struct Path: Shape { public init() {}; public init(_ build: (inout Path) -> Void) {}
    public mutating func move(to: CGPoint) {}; public mutating func addLine(to: CGPoint) {}; public mutating func addRect(_: CGRect) {}; public mutating func closeSubpath() {}
    public func path(in _: CGRect) -> Path { self } }
public protocol Shape: View, Sendable { func path(in rect: CGRect) -> Path }
extension Shape where Body == Never { public var body: Never { return fatalError() } }
extension Shape {
    public func fill(_: some ShapeStyle = Color.primary) -> some Shape { self }
    public func stroke(_: some ShapeStyle, lineWidth: CGFloat = 1) -> some Shape { self }
    public func stroke(_: some ShapeStyle, style: StrokeStyle) -> some Shape { self }
    public func strokeBorder(_: some ShapeStyle, lineWidth: CGFloat = 1) -> some View { self }
    public func strokeBorder(_: some ShapeStyle, style: StrokeStyle) -> some View { self }
    public func trim(from: CGFloat = 0, to: CGFloat = 1) -> some Shape { self }
}
public enum RoundedCornerStyle: Sendable { case circular, continuous }
public struct RoundedRectangle: Shape { public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) {}; public func path(in _: CGRect) -> Path { stub() } }
public struct UnevenRoundedRectangle: Shape { public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {}; public func path(in _: CGRect) -> Path { stub() } }
public struct Rectangle: Shape { public init() {}; public func path(in _: CGRect) -> Path { stub() } }
public struct Capsule: Shape { public init(style: RoundedCornerStyle = .continuous) {}; public func path(in _: CGRect) -> Path { stub() } }
public struct Circle: Shape { public init() {}; public func path(in _: CGRect) -> Path { stub() } }
extension Shape where Self == Capsule { public static var capsule: Capsule { stub() } }
extension Shape where Self == Circle { public static var circle: Circle { stub() } }

// MARK: - Animation

public struct Animation: Sendable {
    public static func smooth(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { stub() }
    public static func snappy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { stub() }
    public static func spring(duration: Double = 0.5, bounce: Double = 0) -> Animation { stub() }
    public static func easeInOut(duration: Double) -> Animation { stub() }
    public static func easeOut(duration: Double) -> Animation { stub() }
    public static func easeIn(duration: Double) -> Animation { stub() }
    public static func linear(duration: Double) -> Animation { stub() }
    public func delay(_: Double) -> Animation { self }
    public func repeatForever(autoreverses: Bool = true) -> Animation { self }
}
@discardableResult public func withAnimation<R>(_: Animation? = nil, _ body: () throws -> R) rethrows -> R { try body() }
public protocol Animatable { associatedtype AnimatableData; var animatableData: AnimatableData { get set } }
public struct AnyTransition: Sendable {
    public static let opacity: AnyTransition = stub(), identity: AnyTransition = stub(), scale: AnyTransition = stub()
    public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition { stub() }
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyTransition { stub() }
    public static func move(edge: Edge) -> AnyTransition { stub() }
    public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition { stub() }
    public func combined(with: AnyTransition) -> AnyTransition { self }
    public func animation(_: Animation?) -> AnyTransition { self }
}
public struct ContentTransition: Sendable { public static let opacity: ContentTransition = stub(), interpolate: ContentTransition = stub()
    public static func numericText(countsDown: Bool = false) -> ContentTransition { stub() }
    public static func symbolEffect(_: ReplaceEffect) -> ContentTransition { stub() } }
public struct ReplaceEffect: Sendable { public static let replace: ReplaceEffect = stub() }
public struct Angle: Sendable { public static func degrees(_: Double) -> Angle { stub() } }

// MARK: - Layout values

public enum Edge: Sendable { case top, bottom, leading, trailing
    public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
        public static let top = Set(rawValue: 1), bottom = Set(rawValue: 2), leading = Set(rawValue: 4), trailing = Set(rawValue: 8), horizontal = Set(rawValue: 12), vertical = Set(rawValue: 3), all = Set(rawValue: 15) } }
public struct EdgeInsets { public init(top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0) {}; public var top: CGFloat { stub() }; public var bottom: CGFloat { stub() }; public var leading: CGFloat { stub() }; public var trailing: CGFloat { stub() } }
public struct Alignment: Sendable { public static let center: Alignment = stub(), leading: Alignment = stub(), trailing: Alignment = stub(), top: Alignment = stub(), bottom: Alignment = stub(), topLeading: Alignment = stub(), topTrailing: Alignment = stub(), bottomLeading: Alignment = stub(), bottomTrailing: Alignment = stub() }
public struct HorizontalAlignment: Sendable { public static let leading: HorizontalAlignment = stub(), center: HorizontalAlignment = stub(), trailing: HorizontalAlignment = stub() }
public struct VerticalAlignment: Sendable { public static let top: VerticalAlignment = stub(), center: VerticalAlignment = stub(), bottom: VerticalAlignment = stub(), firstTextBaseline: VerticalAlignment = stub(), lastTextBaseline: VerticalAlignment = stub() }
public struct SafeAreaRegions: Sendable { public static let all: SafeAreaRegions = stub(), container: SafeAreaRegions = stub(), keyboard: SafeAreaRegions = stub() }
public enum VerticalEdge: Sendable { case top, bottom }
public enum TextAlignment: Sendable { case leading, center, trailing }
public enum ContentMode: Sendable { case fit, fill }
public struct Axis: Sendable { public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) } }
public enum Visibility: Sendable { case automatic, visible, hidden }
@MainActor public struct GeometryProxy { public var size: CGSize { stub() }; public var safeAreaInsets: EdgeInsets { stub() }; public func frame(in: CoordinateSpace) -> CGRect { stub() } }
public enum CoordinateSpace: Sendable { case local, global }
public struct GridItem: Sendable { public enum Size: Sendable { case adaptive(minimum: CGFloat, maximum: CGFloat = .infinity), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), fixed(CGFloat) }
    public init(_: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) {} }

// MARK: - Text

public struct Font: Sendable, Hashable {
    public enum Weight: Sendable { case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black }
    public enum Design: Sendable { case `default`, serif, rounded, monospaced }
    public static let largeTitle: Font = stub(), title: Font = stub(), title2: Font = stub(), title3: Font = stub(), headline: Font = stub(), subheadline: Font = stub(), body: Font = stub(), callout: Font = stub(), footnote: Font = stub(), caption: Font = stub(), caption2: Font = stub()
    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { stub() }
    public static func custom(_: String, size: CGFloat) -> Font { stub() }
    public init(_: UIFont) {}
    public func weight(_: Weight) -> Font { self }
    public func monospaced() -> Font { self }
    public func monospacedDigit() -> Font { self }
}
/// A literal shown as text is a key; a `String` is shown as it is.
public struct LocalizedStringKey: ExpressibleByStringInterpolation { public init(stringLiteral: String) {} }
extension Date { public struct ViewStyle: Sendable { public static let date: ViewStyle = stub(), time: ViewStyle = stub(), relative: ViewStyle = stub() } }
public struct Text: Leaf {
    public init(_: LocalizedStringKey) {}
    @_disfavoredOverload public init(_: some StringProtocol) {}
    public init(_: Date, style: Date.ViewStyle) {}
    public static func + (a: Text, b: Text) -> Text { a }
    public init<F: FormatStyle>(_: F.FormatInput, format: F) where F.FormatOutput == String, F.FormatInput: Equatable {}
}

// MARK: - Containers and controls

public struct VStack<C: View>: Leaf { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct HStack<C: View>: Leaf { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct ZStack<C: View>: Leaf { public init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {} }
public struct LazyVStack<C: View>: Leaf { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct LazyVGrid<C: View>: Leaf { public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {} }
public struct Group<C: View>: Leaf { public init(@ViewBuilder content: () -> C) {} }
public struct ScrollView<C: View>: Leaf { public init(_: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> C) {} }
public struct NavigationStack<C: View>: Leaf { public init(@ViewBuilder root: () -> C) {} }
public struct ViewThatFits<C: View>: Leaf { public init(in: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> C) {} }
public struct Form<C: View>: Leaf { public init(@ViewBuilder content: () -> C) {} }
public struct List<C: View>: Leaf { public init(@ViewBuilder content: () -> C) {} }
public struct GeometryReader<C: View>: Leaf { public init(@ViewBuilder content: @escaping (GeometryProxy) -> C) {} }
public struct Section<C: View>: Leaf {
    public init(@ViewBuilder content: () -> C) {}
    public init(_: LocalizedStringKey, @ViewBuilder content: () -> C) {}
    @_disfavoredOverload public init(_: some StringProtocol, @ViewBuilder content: () -> C) {}
}
public struct ForEach<C: View>: Leaf {
    public init<D: RandomAccessCollection>(_: D, @ViewBuilder content: @escaping (D.Element) -> C) where D.Element: Identifiable {}
    public init<D: RandomAccessCollection, I: Hashable>(_: D, id: KeyPath<D.Element, I>, @ViewBuilder content: @escaping (D.Element) -> C) {}
    public init(_: Range<Int>, @ViewBuilder content: @escaping (Int) -> C) {}
}
public struct Spacer: Leaf { public init(minLength: CGFloat? = nil) {} }
public struct Divider: Leaf { public init() {} }
public struct Image: Leaf { public init(systemName: String) {}; public init(_: String) {}; public init(uiImage: UIImage) {}; public init(decorative: CGImage, scale: CGFloat) {}
    public enum Interpolation: Sendable { case none, low, medium, high }
    public func resizable() -> Image { self }; public func interpolation(_: Interpolation) -> Image { self }; public func renderingMode(_: RenderingMode?) -> Image { self }
    public enum RenderingMode: Sendable { case template, original } }
public struct Label<T: View, I: View>: Leaf { public init(@ViewBuilder title: () -> T, @ViewBuilder icon: () -> I) {} }
extension Label where T == Text, I == Image {
    public init(_: LocalizedStringKey, systemImage: String) {}
    @_disfavoredOverload public init(_: some StringProtocol, systemImage: String) {}
}
public struct ButtonRole: Equatable, Sendable { let id: Int; public static let destructive = ButtonRole(id: 0), cancel = ButtonRole(id: 1) }
public struct Button<L: View>: Leaf {
    public init(role: ButtonRole? = nil, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> L) {}
}
extension Button where L == Text {
    public init(_: LocalizedStringKey, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload public init(_: some StringProtocol, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) {}
}
extension Button where L == Label<Text, Image> {
    public init(_: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) {}
    @_disfavoredOverload public init(_: some StringProtocol, systemImage: String, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) {}
}
public struct Menu<L: View, C: View>: Leaf { public init(@ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension Menu where L == Label<Text, Image> {
    public init(_: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> C) {}
    @_disfavoredOverload public init(_: some StringProtocol, systemImage: String, @ViewBuilder content: () -> C) {}
}
extension Menu where L == Text { public init(_: LocalizedStringKey, @ViewBuilder content: () -> C) {}; @_disfavoredOverload public init(_: some StringProtocol, @ViewBuilder content: () -> C) {} }
public struct Picker<L: View, V: Hashable, C: View>: Leaf { public init(selection: Binding<V>, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L) {} }
extension Picker where L == Text { public init(_: LocalizedStringKey, selection: Binding<V>, @ViewBuilder content: () -> C) {} }
extension Picker where L == Label<Text, Image> { public init(_: LocalizedStringKey, systemImage: String, selection: Binding<V>, @ViewBuilder content: () -> C) {} }
public struct Toggle<L: View>: Leaf { public init(isOn: Binding<Bool>, @ViewBuilder label: () -> L) {} }
extension Toggle where L == Text { public init(_: LocalizedStringKey, isOn: Binding<Bool>) {} }
extension Toggle where L == Label<Text, Image> { public init(_: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>) {} }
public struct TextField: Leaf { @_disfavoredOverload public init(_: some StringProtocol, text: Binding<String>) {}; public init(_: LocalizedStringKey, text: Binding<String>, axis: Axis.Set = .horizontal) {} }
public struct ColorPicker: Leaf { public init(_: LocalizedStringKey, selection: Binding<Color>, supportsOpacity: Bool = true) {} }
public struct ProgressView: Leaf { public init() {}; public init(_: LocalizedStringKey) {} }
public struct ContentUnavailableView<L: View, D: View, A: View>: Leaf { public init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D = { EmptyView() }, @ViewBuilder actions: () -> A = { EmptyView() }) {} }

// MARK: - Styles

public struct ButtonStyleConfiguration { public struct Label: Leaf {}; public var label: Label { stub() }; public var isPressed: Bool { stub() }; public var role: ButtonRole? { stub() } }
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; typealias Configuration = ButtonStyleConfiguration; @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body }
@MainActor public protocol PrimitiveButtonStyle {}
public struct BuiltInStyle: PrimitiveButtonStyle, PickerStyle, LabelStyle {}
extension PrimitiveButtonStyle where Self == BuiltInStyle { public static var plain: BuiltInStyle { stub() }; public static var bordered: BuiltInStyle { stub() }; public static var borderless: BuiltInStyle { stub() }; public static var borderedProminent: BuiltInStyle { stub() } }
@MainActor public protocol PickerStyle {}
extension PickerStyle where Self == BuiltInStyle { public static var inline: BuiltInStyle { stub() }; public static var segmented: BuiltInStyle { stub() }; public static var menu: BuiltInStyle { stub() } }
@MainActor public protocol LabelStyle {}
extension LabelStyle where Self == BuiltInStyle { public static var iconOnly: BuiltInStyle { stub() }; public static var titleAndIcon: BuiltInStyle { stub() } }
public enum ControlSize: Sendable { case mini, small, regular, large }
public struct AccessibilityTraits: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
    public static let isSelected = AccessibilityTraits(rawValue: 1), isButton = AccessibilityTraits(rawValue: 2), isHeader = AccessibilityTraits(rawValue: 4) }
public enum AccessibilityChildBehavior: Sendable { case ignore, contain, combine }
public struct PulseEffect: Sendable { public static let pulse: PulseEffect = stub() }

// MARK: - Toolbars, files, gestures, drag and drop

public struct ToolbarItemPlacement: Sendable { public static let confirmationAction: ToolbarItemPlacement = stub(), cancellationAction: ToolbarItemPlacement = stub(), primaryAction: ToolbarItemPlacement = stub(), topBarLeading: ToolbarItemPlacement = stub(), topBarTrailing: ToolbarItemPlacement = stub(), principal: ToolbarItemPlacement = stub() }
@MainActor public protocol ToolbarContent {}
public struct ToolbarItem<C: View>: ToolbarContent { public init(placement: ToolbarItemPlacement = .primaryAction, @ViewBuilder content: () -> C) {} }
public struct ToolbarTuple: ToolbarContent {}
@MainActor @resultBuilder public enum ToolbarContentBuilder {
    public static func buildBlock<each C: ToolbarContent>(_: repeat each C) -> ToolbarTuple { stub() }
    public static func buildIf<C: ToolbarContent>(_: C?) -> ToolbarTuple { stub() }
}
public enum TitleDisplayMode: Sendable { case inline, large, automatic }
public struct FileDocumentReadConfiguration { public var file: FileWrapper { stub() } }
public struct FileDocumentWriteConfiguration {}
public protocol FileDocument { typealias ReadConfiguration = FileDocumentReadConfiguration; typealias WriteConfiguration = FileDocumentWriteConfiguration
    static var readableContentTypes: [UTType] { get }; init(configuration: ReadConfiguration) throws; func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper }
public final class FileWrapper { public init(regularFileWithContents: Data) {}; public var regularFileContents: Data? { nil } }
@MainActor public protocol Gesture<Value> { associatedtype Value }
public struct AnyGestureOf<Value>: Gesture {}
extension Gesture {
    public func onChanged(_: @escaping (Value) -> Void) -> AnyGestureOf<Value> { stub() }
    public func onEnded(_: @escaping (Value) -> Void) -> AnyGestureOf<Value> { stub() }
}
public struct DragGesture: Gesture { public struct Value: Sendable { public var translation: CGSize { stub() }; public var location: CGPoint { stub() } }; public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) {} }
public protocol Transferable {}
extension String: Transferable {}

// MARK: - Modifiers

extension View {
    public func modifier<M: ViewModifier>(_: M) -> some View { self }
    public func padding(_: CGFloat) -> some View { self }
    public func padding(_: Edge.Set = .all, _: CGFloat? = nil) -> some View { self }
    public func padding(_: EdgeInsets) -> some View { self }
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    public func fixedSize() -> some View { self }
    public func fixedSize(horizontal: Bool, vertical: Bool) -> some View { self }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    public func offset(_: CGSize) -> some View { self }
    public func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    public func aspectRatio(_: CGFloat? = nil, contentMode: ContentMode) -> some View { self }
    public func scaledToFit() -> some View { self }
    public func scaledToFill() -> some View { self }
    public func ignoresSafeArea(_: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View { self }
    public func safeAreaInset(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> some View) -> some View { self }
    public func zIndex(_: Double) -> some View { self }

    public func font(_: Font?) -> some View { self }
    public func foregroundStyle(_: some ShapeStyle) -> some View { self }
    public func tint(_: some ShapeStyle) -> some View { self }
    public func tint(_: Color?) -> some View { self }
    public func tracking(_: CGFloat) -> some View { self }
    public func lineLimit(_: Int?) -> some View { self }
    public func lineSpacing(_: CGFloat) -> some View { self }
    public func monospacedDigit() -> some View { self }
    public func minimumScaleFactor(_: CGFloat) -> some View { self }
    public func multilineTextAlignment(_: TextAlignment) -> some View { self }

    public func background(_: some ShapeStyle, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { self }
    public func background(_: some ShapeStyle, in: some Shape) -> some View { self }
    public func background(alignment: Alignment = .center, @ViewBuilder content: () -> some View) -> some View { self }
    @_disfavoredOverload public func background(_: some View, alignment: Alignment = .center) -> some View { self }
    public func overlay(alignment: Alignment = .center, @ViewBuilder content: () -> some View) -> some View { self }
    public func overlay(_: some View, alignment: Alignment = .center) -> some View { self }
    public func opacity(_: Double) -> some View { self }
    public func clipShape(_: some Shape) -> some View { self }
    public func clipped() -> some View { self }
    public func mask(@ViewBuilder _: () -> some View) -> some View { self }
    public func contentShape(_: some Shape) -> some View { self }
    public func shadow(color: Color = .black, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    public func scaleEffect(_: CGFloat, anchor: UnitPoint = .center) -> some View { self }
    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { self }
    public func rotationEffect(_: Angle, anchor: UnitPoint = .center) -> some View { self }
    public func rotation3DEffect(_: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some View { self }
    public func blur(radius: CGFloat) -> some View { self }
    public func drawingGroup() -> some View { self }
    public func compositingGroup() -> some View { self }

    public func animation<V: Equatable>(_: Animation?, value: V) -> some View { self }
    public func transition(_: AnyTransition) -> some View { self }
    public func contentTransition(_: ContentTransition) -> some View { self }
    public func symbolEffect<V: Equatable>(_: PulseEffect, value: V) -> some View { self }
    public func symbolEffect(_: PulseEffect, isActive: Bool = true) -> some View { self }
    public func matchedGeometryEffect(id: some Hashable, in: Namespace.ID) -> some View { self }
    public func id(_: some Hashable) -> some View { self }
    public func tag(_: some Hashable) -> some View { self }

    public func buttonStyle(_: some ButtonStyle) -> some View { self }
    @_disfavoredOverload public func buttonStyle(_: some PrimitiveButtonStyle) -> some View { self }
    public func labelStyle(_: some LabelStyle) -> some View { self }
    public func pickerStyle(_: some PickerStyle) -> some View { self }
    public func labelsHidden() -> some View { self }
    public func controlSize(_: ControlSize) -> some View { self }
    public func disabled(_: Bool) -> some View { self }
    public func allowsHitTesting(_: Bool) -> some View { self }
    public func scrollIndicators(_: Visibility) -> some View { self }
    public func scrollContentBackground(_: Visibility) -> some View { self }
    public func scrollDisabled(_: Bool) -> some View { self }
    public func menuOrder(_: Visibility) -> some View { self }
    public func statusBarHidden(_: Bool = true) -> some View { self }
    public func preferredColorScheme(_: ColorScheme?) -> some View { self }
    public func textSelection(_: BuiltInStyle) -> some View { self }

    public func accessibilityIdentifier(_: String) -> some View { self }
    public func accessibilityLabel(_: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func accessibilityLabel(_: some StringProtocol) -> some View { self }
    public func accessibilityHint(_: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func accessibilityHint(_: some StringProtocol) -> some View { self }
    public func accessibilityValue(_: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func accessibilityValue(_: some StringProtocol) -> some View { self }
    public func accessibilityHidden(_: Bool) -> some View { self }
    public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { self }
    public func accessibilityAddTraits(_: AccessibilityTraits) -> some View { self }
    public func accessibilityAction(_: @escaping () -> Void) -> some View { self }

    public func onAppear(perform: (() -> Void)? = nil) -> some View { self }
    public func onDisappear(perform: (() -> Void)? = nil) -> some View { self }
    public func onTapGesture(count: Int = 1, perform: @escaping () -> Void) -> some View { self }
    public func onChange<V: Equatable>(of: V, initial: Bool = false, _: @escaping (V, V) -> Void) -> some View { self }
    public func onChange<V: Equatable>(of: V, initial: Bool = false, _: @escaping () -> Void) -> some View { self }
    public func task(_: @escaping @MainActor @Sendable () async -> Void) -> some View { self }
    public func task<I: Equatable>(id: I, _: @escaping @MainActor @Sendable () async -> Void) -> some View { self }
    public func onGeometryChange<T: Equatable>(for: T.Type, of: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View { self }
    public func gesture(_: some Gesture) -> some View { self }
    public func contextMenu(@ViewBuilder menuItems: () -> some View) -> some View { self }
    public func draggable(_: some Transferable) -> some View { self }
    public func draggable(_: some Transferable, @ViewBuilder preview: () -> some View) -> some View { self }
    public func dropDestination<T: Transferable>(for: T.Type, action: @escaping ([T], CGPoint) -> Bool, isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View { self }

    public func navigationTitle(_: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func navigationTitle(_: some StringProtocol) -> some View { self }
    public func navigationBarTitleDisplayMode(_: TitleDisplayMode) -> some View { self }
    public func toolbar(@ToolbarContentBuilder content: () -> some ToolbarContent) -> some View { self }
    public func sheet(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> some View) -> some View { self }
    public func sheet<I: Identifiable>(item: Binding<I?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (I) -> some View) -> some View { self }
    public func interactiveDismissDisabled(_: Bool = true) -> some View { self }
    public func popover(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> some View) -> some View { self }
    public func alert(_: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> some View, @ViewBuilder message: () -> some View) -> some View { self }
    @_disfavoredOverload public func alert(_: some StringProtocol, isPresented: Binding<Bool>, @ViewBuilder actions: () -> some View, @ViewBuilder message: () -> some View) -> some View { self }
    public func alert(_: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: () -> some View) -> some View { self }
    @_disfavoredOverload public func alert(_: some StringProtocol, isPresented: Binding<Bool>, @ViewBuilder actions: () -> some View) -> some View { self }
    public func confirmationDialog(_: LocalizedStringKey, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic, @ViewBuilder actions: () -> some View, @ViewBuilder message: () -> some View) -> some View { self }
    public func fileExporter<D: FileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil, onCompletion: @escaping (Result<URL, Error>) -> Void) -> some View { self }
}
