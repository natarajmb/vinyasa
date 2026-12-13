import Foundation

/// Pure date-to-folder-path formatter shared by both the copy engine and the live Settings preview.
nonisolated public struct DatePathFormatter: Sendable {
    public let calendar: Calendar
    public let locale: Locale

    public init(calendar: Calendar = .current, locale: Locale = .current) {
        var localizedCalendar = calendar
        localizedCalendar.locale = locale
        self.calendar = localizedCalendar
        self.locale = locale
    }

    /// Returns the relative folder path components for `date` under `config`.
    /// For example: `["2003", "October", "19"]`.
    public func folderComponents(for date: Date, config: OrganizationConfig) -> [String] {
        let components = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        let weekday = components.weekday ?? 1

        let yearStr = String(format: "%04d", year)
        let monthNum = String(format: "%02d", month)
        let dayNum = String(format: "%02d", day)
        let monthShort = monthSymbol(at: month, abbreviated: true)
        let monthFull = monthSymbol(at: month, abbreviated: false)
        let weekdayShort = weekdaySymbol(at: weekday, abbreviated: true)
        let weekdayFull = weekdaySymbol(at: weekday, abbreviated: false)

        switch config.level {
        case .single(let format):
            let folder: String = switch format {
            case .isoHyphen:
                "\(yearStr)-\(monthNum)-\(dayNum)"
            case .isoUnderscore:
                "\(yearStr)_\(monthNum)_\(dayNum)"
            case .compactNumeric:
                "\(yearStr)\(monthNum)\(dayNum)"
            case .abbreviatedMonthDayYear:
                "\(monthShort) \(day), \(yearStr)"
            case .fullMonthDayYear:
                "\(monthFull) \(day), \(yearStr)"
            }
            return [folder]

        case .doubleByDay(let format):
            let secondLevel: String = switch format {
            case .monthDayNumeric:
                "\(monthNum)-\(dayNum)"
            case .isoDate:
                "\(yearStr)-\(monthNum)-\(dayNum)"
            case .abbreviatedMonthDay:
                "\(monthShort) \(day)"
            case .fullMonthDay:
                "\(monthFull) \(day)"
            case .numericMonthAndNameDay:
                "\(monthNum) - \(monthShort) \(day)"
            }
            return [yearStr, secondLevel]

        case .doubleByMonth(let format):
            let secondLevel: String = switch format {
            case .numericMonth:
                monthNum
            case .yearMonthNumeric:
                "\(yearStr)-\(monthNum)"
            case .abbreviatedMonth:
                monthShort
            case .fullMonth:
                monthFull
            case .numericAndFullMonth:
                "\(monthNum) - \(monthFull)"
            }
            return [yearStr, secondLevel]

        case .triple(let monthFormat, let dayFormat):
            let monthFolder: String = switch monthFormat {
            case .numeric:
                monthNum
            case .abbreviatedName:
                monthShort
            case .fullName:
                monthFull
            case .numericAndFullName:
                "\(monthNum) - \(monthFull)"
            }

            let dayFolder: String = switch dayFormat {
            case .numeric:
                dayNum
            case .numericAndAbbreviatedWeekday:
                "\(dayNum) - \(weekdayShort)"
            case .numericAndFullWeekday:
                "\(dayNum) - \(weekdayFull)"
            }

            return [yearStr, monthFolder, dayFolder]
        }
    }

    /// Returns the slash-joined relative folder path (e.g. `"2003/October/19"`).
    public func relativePath(for date: Date, config: OrganizationConfig) -> String {
        folderComponents(for: date, config: config).joined(separator: "/")
    }

    /// Builds a Finder-style alphabetically sorted folder hierarchy preview for a list of sample dates.
    public func previewTree(for sampleDates: [Date], config: OrganizationConfig) -> [FolderPreviewNode] {
        final class TrieNode {
            let name: String
            let id: String
            var children: [String: TrieNode] = [:]

            init(id: String, name: String) {
                self.id = id
                self.name = name
            }

            func toPreviewNode() -> FolderPreviewNode {
                let sortedChildren = children.values
                    .sorted {
                        $0.name.localizedStandardCompare($1.name) == .orderedAscending
                    }
                    .map { $0.toPreviewNode() }
                return FolderPreviewNode(id: id, name: name, children: sortedChildren)
            }
        }

        let root = TrieNode(id: "", name: "")
        for date in sampleDates {
            let components = folderComponents(for: date, config: config)
            var current = root
            var pathSoFar = ""
            for component in components {
                pathSoFar = pathSoFar.isEmpty ? component : "\(pathSoFar)/\(component)"
                if let existing = current.children[component] {
                    current = existing
                } else {
                    let next = TrieNode(id: pathSoFar, name: component)
                    current.children[component] = next
                    current = next
                }
            }
        }

        return root.toPreviewNode().children
    }

    // MARK: - Private Helpers

    private func monthSymbol(at month: Int, abbreviated: Bool) -> String {
        let symbols = abbreviated ? calendar.shortStandaloneMonthSymbols : calendar.standaloneMonthSymbols
        let index = month - 1
        guard symbols.indices.contains(index) else {
            return String(format: "%02d", month)
        }
        return symbols[index]
    }

    private func weekdaySymbol(at weekday: Int, abbreviated: Bool) -> String {
        let symbols = abbreviated ? calendar.shortStandaloneWeekdaySymbols : calendar.standaloneWeekdaySymbols
        let index = weekday - 1
        guard symbols.indices.contains(index) else {
            return "\(weekday)"
        }
        return symbols[index]
    }
}
