import Foundation
import Testing
@testable import VinyasaEngine

struct DatePathFormatterTests {
    private let formatter = DatePathFormatter(
        calendar: TestFixtures.utcCalendar,
        locale: Locale(identifier: "en_US")
    )

    // Sunday, October 19, 2003 — reference example date used across Vinyasa's format documentation.
    private let sampleDate = TestFixtures.makeUTCDate(year: 2003, month: 10, day: 19)

    @Test func singleLevelFormats() {
        #expect(formatter.relativePath(for: sampleDate, config: OrganizationConfig(level: .single(.isoHyphen))) == "2003-10-19")
        #expect(formatter.relativePath(for: sampleDate, config: OrganizationConfig(level: .single(.isoUnderscore))) == "2003_10_19")
        #expect(formatter.relativePath(for: sampleDate, config: OrganizationConfig(level: .single(.compactNumeric))) == "20031019")
        #expect(formatter.relativePath(for: sampleDate, config: OrganizationConfig(level: .single(.abbreviatedMonthDayYear))) == "Oct 19, 2003")
        #expect(formatter.relativePath(for: sampleDate, config: OrganizationConfig(level: .single(.fullMonthDayYear))) == "October 19, 2003")
    }

    @Test func doubleLevelByDayFormats() {
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByDay(.monthDayNumeric))) == ["2003", "10-19"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByDay(.isoDate))) == ["2003", "2003-10-19"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByDay(.abbreviatedMonthDay))) == ["2003", "Oct 19"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByDay(.fullMonthDay))) == ["2003", "October 19"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByDay(.numericMonthAndNameDay))) == ["2003", "10 - Oct 19"])
    }

    @Test func doubleLevelByMonthFormats() {
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByMonth(.numericMonth))) == ["2003", "10"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByMonth(.yearMonthNumeric))) == ["2003", "2003-10"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByMonth(.abbreviatedMonth))) == ["2003", "Oct"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByMonth(.fullMonth))) == ["2003", "October"])
        #expect(formatter.folderComponents(for: sampleDate, config: OrganizationConfig(level: .doubleByMonth(.numericAndFullMonth))) == ["2003", "10 - October"])
    }

    @Test func tripleLevelFormats() {
        let numeric = OrganizationConfig(level: .triple(month: .numeric, day: .numeric))
        #expect(formatter.folderComponents(for: sampleDate, config: numeric) == ["2003", "10", "19"])

        let fullNames = OrganizationConfig(level: .triple(month: .fullName, day: .numericAndFullWeekday))
        #expect(formatter.folderComponents(for: sampleDate, config: fullNames) == ["2003", "October", "19 - Sunday"])

        let shortNames = OrganizationConfig(level: .triple(month: .abbreviatedName, day: .numericAndAbbreviatedWeekday))
        #expect(formatter.folderComponents(for: sampleDate, config: shortNames) == ["2003", "Oct", "19 - Sun"])

        let zeroPaddedDate = TestFixtures.makeUTCDate(year: 2024, month: 3, day: 5)
        #expect(formatter.folderComponents(for: zeroPaddedDate, config: numeric) == ["2024", "03", "05"])
    }

    @Test func previewTreeDeduplicatesAndSortsLikeFinder() {
        let dates = [
            TestFixtures.makeUTCDate(year: 2024, month: 10, day: 19),
            TestFixtures.makeUTCDate(year: 2024, month: 10, day: 19),
            TestFixtures.makeUTCDate(year: 2024, month: 4, day: 2),
            TestFixtures.makeUTCDate(year: 2023, month: 12, day: 25)
        ]

        let config = OrganizationConfig(level: .triple(month: .fullName, day: .numeric))
        let tree = formatter.previewTree(for: dates, config: config)

        #expect(tree.map(\.name) == ["2023", "2024"])
        // Textual month names sort alphabetically in Finder (April before October).
        #expect(tree[1].children.map(\.name) == ["April", "October"])
        #expect(tree[1].children[1].children.map(\.name) == ["19"])
    }
}
