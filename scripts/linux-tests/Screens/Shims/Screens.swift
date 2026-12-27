// The parts the screens use that belong to UIKit, or to files that aren't checked here.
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

struct NotebookCoverView: View { var isStill = false; let open: () -> Void; var body: some View { EmptyView() } }
struct RecognitionCheckView: View { let drawing: PKDrawing; var body: some View { EmptyView() } }

extension UIGraphicsImageRenderer { convenience init(size: CGSize) { self.init(size: size, format: UIGraphicsImageRendererFormat()) } }
extension UIGraphicsImageRendererContext { struct Drawing { func fillEllipse(in: CGRect) {} }; var cgContext: Drawing { Drawing() } }
extension BuildStamp { @MainActor static var label: some View { EmptyView() } }
