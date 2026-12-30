import Foundation

enum StripShape: String, CaseIterable {
    case square, circle, bar

    var dimensions: (width: Double, height: Double, radius: Double) {
        switch self {
        case .square: return (44, 44, 12)
        case .circle: return (44, 44, 22)
        case .bar: return (20, 96, 10)
        }
    }

    private static let key = "LCAB.stripShape"

    func save(in defaults: UserDefaults) {
        defaults.set(rawValue, forKey: Self.key)
    }

    static func selection(in defaults: UserDefaults, width: Double, height: Double,
                          radius: Double) -> StripShape {
        if let name = defaults.string(forKey: key), let shape = StripShape(rawValue: name) {
            return shape
        }
        // Older versions stored only dimensions. Infer once without changing them.
        let shape: StripShape
        if height > width * 1.3 {
            shape = .bar
        } else {
            shape = radius >= min(width, height) * 0.4 ? .circle : .square
        }
        shape.save(in: defaults)
        return shape
    }
}
