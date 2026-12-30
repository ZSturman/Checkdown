import CoreGraphics
import Foundation
import Vision

/// Words found by Apple Vision, on this device.
struct TextReader {
    struct Match {
        var text: String
        var numbers: [Int]
        /// A fraction of the picture, from the top left.
        var frame: CGRect
        var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
    }

    private let lines: [VNRecognizedText]

    /// Matches a number. A lone zero is often read as the letter O, and a one as I or l, so those are accepted inside numbers.
    static let number = "([0-9OoIl]+)\\b"
    private static func value(_ text: Substring) -> Int? {
        Int(String(text.map { "Oo".contains($0) ? "0" : "Il".contains($0) ? "1" : $0 }))
    }

    init(_ image: CGImage) throws {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        lines = (request.results ?? []).compactMap { $0.topCandidates(1).first }
    }

    /// Every place a pattern appears, top to bottom. Two labels that were joined into one line are still found separately.
    func matches(_ pattern: String) -> [Match] {
        let expression = try! NSRegularExpression(pattern: pattern)
        return lines.flatMap { line -> [Match] in
            let text = line.string
            return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { result in
                guard let range = Range(result.range, in: text), let box = try? line.boundingBox(for: range)?.boundingBox else { return nil }
                let numbers = (1..<max(1, result.numberOfRanges)).compactMap { group in
                    Range(result.range(at: group), in: text).flatMap { Self.value(text[$0]) }
                }
                return Match(text: String(text[range]), numbers: numbers,
                             frame: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
            }
        }
        .sorted { $0.frame.midY < $1.frame.midY }
    }

    func first(_ pattern: String) -> Match? { matches(pattern).first }
    var allText: [String] { lines.map(\.string) }
}
