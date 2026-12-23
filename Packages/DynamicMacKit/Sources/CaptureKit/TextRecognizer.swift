import CoreGraphics
import Foundation
import Vision

/// Reads text in images on this Mac. Nothing is sent anywhere.
public nonisolated enum TextRecognizer {
    /// The languages this version of macOS can read.
    public static var languages: [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? []
    }

    @concurrent static func text(in data: Data, language: String?) async throws -> String {
        try recognize(VNImageRequestHandler(data: data), language)
    }

    @concurrent static func text(in image: CGImage, language: String?) async throws -> String {
        try recognize(VNImageRequestHandler(cgImage: image), language)
    }

    private static func recognize(_ handler: VNImageRequestHandler, _ language: String?) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = language == nil
        if let language { request.recognitionLanguages = [language] }
        // Vision leaves large objects behind, which would otherwise stay until much later.
        return try autoreleasepool {
            try handler.perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }
    }
}
