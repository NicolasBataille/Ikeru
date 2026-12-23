import Foundation

/// A grammar point with explanation and examples.
/// This is a plain value type for static content from the SQLite bundle.
public struct GrammarPoint: Sendable, Codable, Identifiable, Equatable {

    /// Unique identifier for the grammar point.
    public let id: Int

    /// JLPT level classification.
    public let jlptLevel: JLPTLevel

    /// Short title describing the grammar point (e.g., "は (Topic Marker)").
    public let title: String

    /// Detailed explanation of the grammar point.
    public let explanation: String

    /// Example sentences demonstrating usage.
    public let examples: [String]

    /// The Japanese of each example with its readings, `水(みず)を飲(の)みます。`,
    /// in the order of `examples`. Empty when the bundle has none.
    public let annotatedExamples: [String]

    public init(
        id: Int,
        jlptLevel: JLPTLevel,
        title: String,
        explanation: String,
        examples: [String],
        annotatedExamples: [String] = []
    ) {
        self.id = id
        self.jlptLevel = jlptLevel
        self.title = title
        self.explanation = explanation
        self.examples = examples
        self.annotatedExamples = annotatedExamples
    }
}
