// Compile with StripShape.swift on macOS.
import Foundation

@main
enum StripShapeTests {
    static func main() {
        let name = "LCAB.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        for shape in StripShape.allCases {
            defaults.removePersistentDomain(forName: name)
            let (w, h, r) = shape.dimensions
            precondition(StripShape.selection(in: defaults, width: w, height: h, radius: r) == shape)
            precondition(StripShape.selection(in: defaults, width: 30, height: 111, radius: 6) == shape)
            for selection in StripShape.allCases {
                selection.save(in: defaults)
                let reopened = UserDefaults(suiteName: name)!
                precondition(StripShape.selection(in: reopened, width: w, height: h, radius: r) == selection)
            }
        }
        print("PASS: preset migration, slider edits and reopening all three shapes")
    }
}
