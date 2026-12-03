import CoreGraphics
import CoreML
import CoreVideo
import Foundation

enum DetectorError: LocalizedError {
    case modelMissing
    case inputFailed
    case predictionFailed

    var errorDescription: String? {
        switch self {
        case .modelMissing: "The counting model is missing from the app."
        case .inputFailed: "Couldn't prepare the photo."
        case .predictionFailed: "The counting model didn't return a result."
        }
    }
}

/// Counts planks with PlankCounter.mlpackage, entirely on the phone.
///
/// The model does every step itself, so this class only passes the photo and the four corners:
/// it greys out everything outside the area, crops and pads to a square exactly as in training,
/// runs the detector, removes overlapping and half-plank boxes, keeps boxes centred in the area,
/// joins split halves and drops slivers under half a plank wide.
final class PlankDetector: @unchecked Sendable {
    private let model: MLModel

    init() throws {
        guard let url = Bundle.main.url(forResource: "PlankCounter", withExtension: "mlmodelc") else {
            throw DetectorError.modelMissing
        }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        model = try MLModel(contentsOf: url, configuration: config)
    }

    /// Plank boxes in photo pixels. The image must be upright (orientation already applied).
    func detect(in image: CGImage, quad: Quad) throws -> [CGRect] {
        guard let photo = try? MLFeatureValue(
            cgImage: image,
            pixelsWide: image.width,
            pixelsHigh: image.height,
            pixelFormatType: kCVPixelFormatType_32BGRA,
            options: nil
        ) else { throw DetectorError.inputFailed }

        let area = try MLMultiArray(shape: [8], dataType: .float32)
        for (i, point) in quad.points.enumerated() {
            area[2 * i] = NSNumber(value: Float(point.x))
            area[2 * i + 1] = NSNumber(value: Float(point.y))
        }

        let input = try MLDictionaryFeatureProvider(dictionary: ["photo": photo, "area": MLFeatureValue(multiArray: area)])
        let output = try model.prediction(from: input)
        guard let count = output.featureValue(for: "count")?.multiArrayValue?[0].intValue,
              let boxes = output.featureValue(for: "boxes")?.multiArrayValue
        else { throw DetectorError.predictionFailed }

        return (0..<count).map { i in
            let value = { (j: Int) in CGFloat(boxes[[i, j] as [NSNumber]].floatValue) }
            return CGRect(x: value(0), y: value(1), width: value(2) - value(0), height: value(3) - value(1))
        }
    }
}

/// Numbering order and small helpers. The clean-up rules now run inside PlankCounter.mlpackage.
enum PlankRules {
    static func median(_ values: [CGFloat]) -> CGFloat {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    /// Number planks the way a person counts a stack: column by column, left to right,
    /// top to bottom within a column.
    static func readingOrder<T>(_ items: [T], rect: @escaping (T) -> CGRect) -> [T] {
        var columns: [[T]] = []
        for item in items.sorted(by: { rect($0).midX < rect($1).midX }) {
            let r = rect(item)
            let match = columns.firstIndex { column in
                let minX = column.map { rect($0).minX }.reduce(0, +) / CGFloat(column.count)
                let maxX = column.map { rect($0).maxX }.reduce(0, +) / CGFloat(column.count)
                return r.midX >= minX && r.midX <= maxX
            }
            if let match { columns[match].append(item) } else { columns.append([item]) }
        }
        let centre = { (column: [T]) in column.map { rect($0).midX }.reduce(0, +) / CGFloat(column.count) }
        return columns
            .sorted { centre($0) < centre($1) }
            .flatMap { $0.sorted { rect($0).minY < rect($1).minY } }
    }
}
