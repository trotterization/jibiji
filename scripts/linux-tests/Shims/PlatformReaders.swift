import Foundation
import PencilKit

// Stand-ins for the readers that need Vision, ONNX Runtime or SwiftUI. They read nothing, as on a device without models.
// Tests that inject their own readings do not use them.

actor VisionInkReader {
    static let shared = VisionInkReader()
    func lineReadings(in drawing: PKDrawing, includeMobileModel: Bool = true) async throws -> [String] { [] }
    func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] { [] }
}

struct PinyinOCRResult: Sendable { var text: String? = nil, lines: [String] = [] }

actor PinyinOCR {
    static let shared = PinyinOCR()
    func serverAndMobileReadings(_ drawing: PKDrawing) -> (server: [String], mobile: [String]) { ([], []) }
    func readings(_ drawing: PKDrawing) -> [String] { [] }
    func recognizeMobile(_ drawing: PKDrawing) -> PinyinOCRResult { .init() }
}

actor PaddleTextPipeline {
    static let shared = PaddleTextPipeline()
    static let isInstalled = false
    func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] { [] }
}

enum RecognitionProbe {
    static let preferredLanguages = [Locale.Language(identifier: "zh-Hans"), Locale.Language(identifier: "en-US")]
}

enum BuildStamp { static let commit = "linux" }

let kCFStringTransformMandarinLatin = StringTransform("Han-Latin")
func CFStringTransform(_ s: NSMutableString, _: Void?, _ transform: StringTransform, _ reverse: Bool) {
    if let result = (s as String).applyingTransform(transform, reverse: reverse) { s.setString(result) }
}
extension NSMutableString { func setString(_ s: String) { replaceCharacters(in: NSRange(location: 0, length: length), with: s) } }
extension URL {
    static var applicationSupportDirectory: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0] }
}
