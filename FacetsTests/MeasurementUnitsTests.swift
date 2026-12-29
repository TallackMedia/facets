import Foundation
import Testing

/// The app and the Get Model Dimensions shortcut read the same default.
@Suite struct MeasurementUnitsTests {
    let suite = "FacetsTests-\(UUID().uuidString)"

    @Test func unsetIsMillimetres() throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(MeasurementUnits.saved(in: defaults) == .millimetres)
    }

    @Test func aChoiceOfInchesIsKept() throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("inches", forKey: MeasurementUnits.defaultsKey)
        #expect(MeasurementUnits.saved(in: defaults) == .inches)
    }
}
