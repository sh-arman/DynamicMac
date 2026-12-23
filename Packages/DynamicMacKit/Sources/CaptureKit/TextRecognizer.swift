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
        try recognize(language) { VNImageRequestHandler(data: data) }
    }

    @concurrent static func text(in image: CGImage, language: String?) async throws -> String {
        try recognize(language) { VNImageRequestHandler(cgImage: image) }
    }

    private static func recognize(_ language: String?, _ makeHandler: () -> VNImageRequestHandler) throws -> String {
        // Vision leaves large objects behind, and the handler the whole picture, which would stay until much later.
        try autoreleasepool {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = language == nil
            if let language { request.recognitionLanguages = [language] }
            try makeHandler().perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }
    }
}
