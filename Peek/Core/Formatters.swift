import Foundation

/// Small, testable text helpers shared by the UI.
enum Formatters {
    static func relativeTime(_ date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 45 { return "just now" }
        if seconds < 90 { return "a minute ago" }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return "\(minutes) min ago" }
        let hours = minutes / 60
        if hours < 24 { return hours == 1 ? "1 hour ago" : "\(hours) hours ago" }
        let days = hours / 24
        if days == 1 { return "yesterday" }
        if days < 30 { return "\(days) days ago" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: date)
    }

    static func relativeTime(_ date: Date, relativeTo now: Date) -> String { relativeTime(date, now: now) }

    static func milliseconds(_ value: Double?) -> String {
        guard let value else { return "Not measured" }
        if value < 10 { return String(format: "%.1f ms", value) }
        return String(format: "%.0f ms", value)
    }

    static func latencyShort(_ value: Double?) -> String {
        guard let value else { return "n/a" }
        if value < 10 { return String(format: "%.1f ms", value) }
        return String(format: "%.0f ms", value)
    }

    static func rssi(_ value: Int?) -> String {
        guard let value else { return "Not available" }
        return "\(value) dBm"
    }

    static func mbits(_ value: Double) -> String {
        if value >= 100 { return String(format: "%.0f", value) }
        if value >= 10 { return String(format: "%.1f", value) }
        return String(format: "%.2f", value)
    }

    static func clockTime(_ date: Date?) -> String {
        guard let date else { return "Never" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    static func dayAndTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM yyyy, HH:mm"
        return formatter.string(from: date)
    }
}
