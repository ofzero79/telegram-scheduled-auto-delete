import Foundation

/// Presets shown in the Schedule Message sheet's Auto-Delete menu.
/// Values represent seconds *after* the scheduled post is published.
public enum ScheduledAutoDeletePreset: Int32, CaseIterable, Equatable, Codable {
    case oneHour = 3_600
    case sixHours = 21_600
    case twelveHours = 43_200
    case oneDay = 86_400
}

/// Visual urgency phase of a published post's countdown ring.
public enum ScheduledAutoDeletePhase: Equatable {
    case normal
    case warning   // <= 2 hours remaining (or <= 33% of short durations)
    case urgent    // <= 30 minutes remaining (or <= 10% of short durations)
    case expired
}

/// Pure validation, clamping, phase computation, and formatting for per-post auto-delete durations.
public enum ScheduledAutoDeleteConfig {
    /// Minimum allowed custom duration: 1 minute.
    public static let minDurationSeconds: Int32 = 60
    /// Maximum allowed custom duration: 30 days.
    public static let maxDurationSeconds: Int32 = 30 * 86_400

    /// Standard menu presets in display order (excluding Off and Custom...).
    public static let presets: [Int32] = ScheduledAutoDeletePreset.allCases.map(\.rawValue)

    /// Clamps any user-selected duration into `[minDurationSeconds, maxDurationSeconds]`.
    /// Returns `nil` when `seconds` is `nil` or non-positive (meaning Auto-Delete is Off).
    public static func normalizedDuration(_ seconds: Int32?) -> Int32? {
        guard let seconds, seconds > 0 else {
            return nil
        }
        return min(max(seconds, Self.minDurationSeconds), Self.maxDurationSeconds)
    }

    /// Combines days, hours, and minutes from the custom wheel picker into clamped seconds.
    public static func customDuration(days: Int, hours: Int, minutes: Int) -> Int32 {
        let clampedDays = max(0, min(days, 30))
        let clampedHours = max(0, min(hours, 23))
        let clampedMinutes = max(0, min(minutes, 59))
        let total = Int64(clampedDays) * 86_400 + Int64(clampedHours) * 3_600 + Int64(clampedMinutes) * 60
        let bounded = min(max(total, Int64(Self.minDurationSeconds)), Int64(Self.maxDurationSeconds))
        return Int32(bounded)
    }

    /// Breaks a duration in seconds into `(days, hours, minutes)` for the custom wheel picker.
    public static func components(from seconds: Int32) -> (days: Int, hours: Int, minutes: Int) {
        let clamped = Int(min(max(seconds, Self.minDurationSeconds), Self.maxDurationSeconds))
        let days = clamped / 86_400
        let hours = (clamped % 86_400) / 3_600
        let minutes = (clamped % 3_600) / 60
        return (days, hours, minutes)
    }

    /// Computes the remaining fraction in `0.0 ... 1.0` for the circular countdown ring.
    public static func progress(remainingSeconds: TimeInterval, totalSeconds: Int32) -> Double {
        guard totalSeconds > 0 else {
            return 0.0
        }
        let raw = remainingSeconds / Double(totalSeconds)
        return min(max(raw, 0.0), 1.0)
    }

    /// Computes the color/urgency phase for a live countdown badge.
    public static func phase(remainingSeconds: TimeInterval, totalSeconds: Int32) -> ScheduledAutoDeletePhase {
        if remainingSeconds <= 0 {
            return .expired
        }
        let total = Double(max(totalSeconds, 1))
        let urgentThreshold = min(1_800.0, total * 0.10)   // last 30m (or 10% for short timers)
        let warningThreshold = min(7_200.0, total * 0.34)  // last 2h (or 34% for short timers)
        if remainingSeconds <= urgentThreshold {
            return .urgent
        }
        if remainingSeconds <= warningThreshold {
            return .warning
        }
        return .normal
    }

    /// Compact human-readable label for the Schedule sheet row and menu items.
    public static func displayLabel(for seconds: Int32?) -> String {
        guard let seconds = Self.normalizedDuration(seconds) else {
            return "Off"
        }
        if seconds % 86_400 == 0 {
            let days = seconds / 86_400
            return days == 1 ? "1 day" : "\(days) days"
        }
        if seconds % 3_600 == 0 {
            let hours = seconds / 3_600
            return hours == 1 ? "1 hour" : "\(hours) hours"
        }
        if seconds % 60 == 0 {
            let minutes = seconds / 60
            return minutes == 1 ? "1 min" : "\(minutes) mins"
        }
        return "\(seconds)s"
    }

    /// Tabular `H:MM:SS` (or `Dd HH:MM:SS` for >= 24h) countdown text for the message pill.
    public static func formatCountdown(_ remainingSeconds: TimeInterval) -> String {
        let clamped = max(0, Int(remainingSeconds.rounded()))
        let days = clamped / 86_400
        let hours = (clamped % 86_400) / 3_600
        let minutes = (clamped % 3_600) / 60
        let seconds = clamped % 60
        if days > 0 {
            return String(format: "%dd %02d:%02d:%02d", days, hours, minutes, seconds)
        }
        return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    }
}
