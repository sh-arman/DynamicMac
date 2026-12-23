import CoreGraphics
import Foundation
import Vision

/// Reads text in images on this Mac. Nothing is sent anywhere.
nonisolated enum TextRecognizer {
    @concurrent static func text(in data: Data) async throws -> String {
        try recognize(VNImageRequestHandler(data: data))
    }

    @concurrent static func text(in image: CGImage) async throws -> String {
        try recognize(VNImageRequestHandler(cgImage: image))
    }

    private static func recognize(_ handler: VNImageRequestHandler) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
