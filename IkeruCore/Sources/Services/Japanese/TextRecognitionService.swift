import Foundation
import CoreGraphics
// `CGImagePropertyOrientation` and the `CGImageSource` decoding below live in
// ImageIO, which exists on watchOS — unlike Vision. Importing it here rather
// than relying on Vision re-exporting it keeps the watch build compiling.
import ImageIO
import os

// MARK: - Recognized Text Fragment

/// One piece of text the recognition engine returned, with where it sat on the
/// page.
///
/// ## Coordinate convention — read this before fabricating a fixture
///
/// `boundingBox` follows Vision's convention: **normalised** (0…1 on both axes)
/// and **bottom-left origin**, so the top of the page has the *higher* `y`.
/// Reading order is therefore *descending* `y`, not ascending. A test fixture
/// built the other way round passes a naive sort and is wrong on device.
public struct RecognizedTextFragment: Sendable, Equatable {

    /// The text as the engine read it. Never rewritten — the learner's text is
    /// theirs, and any correction happens later, in the editable draft.
    public let text: String

    /// Where the fragment sits, Vision-normalised, bottom-left origin.
    public let boundingBox: CGRect

    /// Engine confidence, 0.0 (no confidence) to 1.0 (certain).
    public let confidence: Double

    public init(text: String, boundingBox: CGRect, confidence: Double) {
        self.text = text
        self.boundingBox = boundingBox
        self.confidence = confidence
    }
}

// MARK: - Recognized Text

/// The assembled result of reading a photo: the page, in reading order.
public struct RecognizedText: Sendable, Equatable {

    /// One entry per visual line, top to bottom.
    public let lines: [String]

    /// The lines joined by `\n`. This is what feeds the editable draft.
    public let text: String

    /// Mean confidence over the fragments that produced this text.
    public let confidence: Double

    public init(lines: [String], text: String, confidence: Double) {
        self.lines = lines
        self.text = text
        self.confidence = confidence
    }

    /// Assemble fragments into a page: group them into visual lines, order them
    /// the way a human reads, join.
    ///
    /// Vision hands its observations back in an order that is not the order of
    /// the page, so position is the only trustworthy signal. Fragments sharing
    /// a line are joined with no separator: Japanese has no inter-word space,
    /// and inserting one would rewrite the learner's text.
    public static func assemble(from fragments: [RecognizedTextFragment]) -> RecognizedText {
        let grouped = readingOrderLines(fragments)
        let lines = grouped.map { line in
            line.map(\.text).joined()
        }
        let confidences = fragments.map(\.confidence)
        let mean = confidences.isEmpty
            ? 0
            : confidences.reduce(0, +) / Double(confidences.count)

        return RecognizedText(
            lines: lines,
            text: lines.joined(separator: "\n"),
            confidence: mean
        )
    }

    /// Group fragments into visual lines and sort everything into reading
    /// order: lines top → bottom, fragments left → right inside a line.
    ///
    /// Two fragments belong to the same line when their vertical midpoints are
    /// closer than half the taller box — a tolerance rather than an equality,
    /// because a photographed page is never perfectly level.
    public static func readingOrderLines(
        _ fragments: [RecognizedTextFragment]
    ) -> [[RecognizedTextFragment]] {
        // Top of the page = higher y (bottom-left origin), hence descending.
        let topDown = fragments.sorted { $0.boundingBox.midY > $1.boundingBox.midY }

        var lines: [[RecognizedTextFragment]] = []
        for fragment in topDown {
            guard let current = lines.last, let reference = current.first else {
                lines.append([fragment])
                continue
            }
            let tallest = max(reference.boundingBox.height, fragment.boundingBox.height)
            let tolerance = tallest / 2
            let gap = abs(reference.boundingBox.midY - fragment.boundingBox.midY)

            if gap <= tolerance {
                lines[lines.count - 1].append(fragment)
            } else {
                lines.append([fragment])
            }
        }

        return lines.map { line in
            line.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
        }
    }
}

// MARK: - Text Recognition Error

/// Errors that can occur while reading text off a photo.
public enum TextRecognitionError: Error, LocalizedError, Equatable, Sendable {

    /// The engine came back with nothing at all.
    ///
    /// Measured on this codebase (Vision, `recognitionLanguages ["ja"]`,
    /// `.accurate`, `usesLanguageCorrection false`): horizontal printed
    /// Japanese is read exactly, **vertical Japanese returns zero characters**,
    /// and none of the four image orientations rescues it. The image was
    /// verified to be properly inked (2.95 % dark pixels against 3.41 % for the
    /// horizontal control), so this is the engine, not the photo.
    ///
    /// Product decision (Nico, 2026-08-19): when nothing comes back we *say*
    /// that vertical text is not supported yet, instead of showing an empty
    /// result or letting the learner believe their photo was bad. The case is
    /// named for what was measured — no horizontal text was found — because we
    /// cannot know the photo actually was vertical.
    case noHorizontalTextFound

    /// The recognition engine itself failed.
    case recognitionFailed(String)

    /// The image data could not be decoded into a picture at all.
    ///
    /// Thrown by ``TextRecognitionService/recognizeText(in:)-(Data)`` when the
    /// bytes handed over are not a picture the device can open. Distinct from
    /// ``noHorizontalTextFound``: nothing was *read* because there was nothing
    /// to read, and telling the learner « vertical text » there would be a lie.
    case imageUnreadable

    /// Catalogue key, rendered by the view layer.
    ///
    /// A key rather than a string: `String(localized:)` inside IkeruCore
    /// resolves the wrong bundle and ignores the app's `AppLocale` override.
    /// See CLAUDE.md.
    public var messageKey: String {
        switch self {
        case .noHorizontalTextFound: "import.photo.error.verticalNotSupported"
        case .recognitionFailed: "import.photo.error.recognitionFailed"
        case .imageUnreadable: "import.photo.error.imageUnreadable"
        }
    }

    /// Developer-facing description. The learner sees `messageKey` instead.
    public var errorDescription: String? {
        switch self {
        case .noHorizontalTextFound:
            "No horizontal Japanese text was found in the image."
        case .recognitionFailed(let detail):
            "Text recognition failed: \(detail)"
        case .imageUnreadable:
            "The image could not be read for recognition."
        }
    }
}

// MARK: - Text Recognition Provider Protocol

/// Abstraction over the recognition backend, so the service can be tested
/// without a camera and the engine can be swapped later.
public protocol TextRecognitionProvider: Sendable {
    /// Return every fragment the engine read, in whatever order it likes —
    /// ordering is the service's job.
    ///
    /// - Parameter orientation: how the pixels are laid out relative to the way
    ///   the photo was framed. A phone camera stores a portrait shot rotated,
    ///   with the rotation recorded in metadata; handing those pixels over as
    ///   if they were upright makes horizontal Japanese arrive sideways, the
    ///   engine read nothing, and the app blame « vertical text » for a photo
    ///   that was perfectly horizontal.
    func recognizeFragments(
        in image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> [RecognizedTextFragment]
}

#if canImport(Vision) && !os(watchOS)
import Vision

// MARK: - Vision Text Recognition Provider

/// On-device recognition of continuous Japanese text using Apple's Vision
/// framework. Fully offline — no network, no paid API.
///
/// The settings below are exactly those the vertical-text measurement was made
/// under (see `TextRecognitionError.noHorizontalTextFound`). Changing them
/// invalidates that measurement, so re-measure before touching them.
/// `usesLanguageCorrection` stays `false`: correcting the learner's text would
/// break the promise that what they photographed is what they get.
public struct VisionTextRecognitionProvider: TextRecognitionProvider, Sendable {

    public init() {}

    public func recognizeFragments(
        in image: CGImage,
        orientation: CGImagePropertyOrientation
    ) async throws -> [RecognizedTextFragment] {
        try await withCheckedThrowingContinuation { continuation in
            var resumed = false

            let request = VNRecognizeTextRequest { request, error in
                guard !resumed else { return }
                resumed = true

                if let error {
                    continuation.resume(throwing: TextRecognitionError.recognitionFailed(
                        error.localizedDescription
                    ))
                    return
                }

                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: [])
                    return
                }

                continuation.resume(returning: Self.fragments(from: observations))
            }

            request.recognitionLanguages = ["ja"]
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false

            let handler = VNImageRequestHandler(
                cgImage: image,
                orientation: orientation,
                options: [:]
            )
            do {
                try handler.perform([request])
            } catch {
                guard !resumed else { return }
                resumed = true
                continuation.resume(throwing: TextRecognitionError.recognitionFailed(
                    error.localizedDescription
                ))
            }
        }
    }

    /// Keep the top candidate of each observation. Continuous text is read line
    /// by line, so — unlike the single-character handwriting path — alternative
    /// candidates are noise here, not choices to offer.
    private static func fragments(
        from observations: [VNRecognizedTextObservation]
    ) -> [RecognizedTextFragment] {
        observations.compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return RecognizedTextFragment(
                text: candidate.string,
                boundingBox: observation.boundingBox,
                confidence: Double(candidate.confidence)
            )
        }
    }
}
#endif

// MARK: - Text Recognition Service

/// Reads Japanese text off a photo, on the device.
///
/// The service owns the product decisions — what counts as « nothing was
/// recognised », and in which order the page is read — so both are testable in
/// one place with a fake provider. The provider only reports what the engine
/// saw.
public struct TextRecognitionService: Sendable {

    private let provider: any TextRecognitionProvider

    public init(provider: any TextRecognitionProvider) {
        self.provider = provider
    }

    #if canImport(Vision) && !os(watchOS)
    public init() {
        self.provider = VisionTextRecognitionProvider()
    }
    #endif

    /// Recognise the text of an image.
    /// - Parameters:
    ///   - image: the photographed or picked page.
    ///   - orientation: how the pixels sit relative to the framing. Defaults to
    ///     `.up`; pass the real one for anything coming out of a camera, or use
    ///     ``recognizeText(in:)-(Data)``, which reads it from the file itself.
    /// - Returns: the page in reading order.
    /// - Throws: ``TextRecognitionError/noHorizontalTextFound`` when the engine
    ///   read nothing usable — the case the vertical-text message hangs on.
    public func recognizeText(
        in image: CGImage,
        orientation: CGImagePropertyOrientation = .up
    ) async throws -> RecognizedText {
        let fragments = try await provider.recognizeFragments(in: image, orientation: orientation)

        // Blank fragments are the same emptiness as no fragments at all: the
        // learner must not be shown an empty « result ».
        let usable = fragments.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !usable.isEmpty else {
            Logger.content.info("Text recognition returned nothing usable (likely vertical text)")
            throw TextRecognitionError.noHorizontalTextFound
        }

        let recognized = RecognizedText.assemble(from: usable)
        Logger.content.info("Text recognition read \(recognized.lines.count) line(s)")
        return recognized
    }

    /// Recognise the text of an encoded picture — what a camera or a photo
    /// library actually hands over.
    ///
    /// This overload exists so the orientation is never lost on the way in.
    /// Decoding with `UIImage(data:)?.cgImage` drops the rotation a phone
    /// records in metadata, and Vision then reads a portrait photo sideways:
    /// zero characters, and the app blaming « vertical text » for a horizontal
    /// page. Here the orientation is read off the file and passed on.
    ///
    /// - Parameter data: the encoded picture (JPEG, HEIC, PNG…).
    /// - Returns: the page in reading order.
    /// - Throws: ``TextRecognitionError/imageUnreadable`` when the bytes are not
    ///   a decodable picture, otherwise the same errors as
    ///   ``recognizeText(in:orientation:)``.
    public func recognizeText(in data: Data) async throws -> RecognizedText {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            Logger.content.error("Text recognition could not decode the image data")
            throw TextRecognitionError.imageUnreadable
        }
        return try await recognizeText(in: image, orientation: Self.orientation(of: source))
    }

    /// The orientation recorded in the file, or `.up` when it says nothing.
    ///
    /// The tag is an integer 1…8 (EXIF); anything outside that range is treated
    /// as absent rather than trusted.
    private static func orientation(of source: CGImageSource) -> CGImagePropertyOrientation {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
              let raw = properties[kCGImagePropertyOrientation] as? UInt32,
              let orientation = CGImagePropertyOrientation(rawValue: raw) else {
            return .up
        }
        return orientation
    }
}
