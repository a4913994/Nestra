import DeviceModels
import Foundation

public struct MediaAnalysisResult: Sendable, Equatable {
    public let assetID: String
    public let sharpnessScore: Double
    public let evidence: [EvidenceItem]

    public init(assetID: String, sharpnessScore: Double, evidence: [EvidenceItem]) {
        self.assetID = assetID
        self.sharpnessScore = sharpnessScore
        self.evidence = evidence
    }
}

public protocol MediaAnalyzing: Sendable {
    func analyzeImage(at url: URL, assetID: String) async throws -> MediaAnalysisResult
}
