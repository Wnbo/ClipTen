import Foundation

@MainActor
enum RecordTimestamp {
    private static let timeOnly = formatter("HH:mm")
    private static let dateAndTime = formatter("MM/dd HH:mm")

    static func string(for date: Date, relativeTo now: Date) -> String {
        let formatter = Calendar.current.isDate(date, inSameDayAs: now) ? timeOnly : dateAndTime
        return formatter.string(from: date)
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = format
        return formatter
    }
}
