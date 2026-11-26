import Foundation

struct WidgetProgressSnapshot: Codable, Equatable {
    static let kind = "EnoughWidget"

    let aerobicMinutes: Double
    let aerobicTargetMinutes: Double
    let strengthDays: Int
    let strengthTargetDays: Int
    let validUntil: Date
    let rollovers: [Rollover]?

    struct Rollover: Codable, Equatable {
        let date: Date
        let aerobicMinutes: Double
        let strengthDays: Int
    }

    static func makeRollovers(
        days: [(start: Date, aerobicMinutes: Double, isStrengthDay: Bool)],
        todayStart: Date,
        calendar: Calendar,
        activityDayStartHour: Int
    ) -> [Rollover] {
        let todayMidnight = calendar.startOfDay(for: todayStart)
        let startHour = min(8, max(0, activityDayStartHour))

        return (1...7).compactMap { offset in
            guard let midnight = calendar.date(byAdding: .day, value: offset, to: todayMidnight),
                  let boundary = calendar.date(byAdding: .hour, value: startHour, to: midnight),
                  let firstDay = calendar.date(byAdding: .day, value: -6, to: boundary)
            else { return nil }

            let remainingDays = days.filter { $0.start >= firstDay && $0.start < boundary }
            return Rollover(
                date: boundary,
                aerobicMinutes: remainingDays.reduce(0) { $0 + $1.aerobicMinutes },
                strengthDays: remainingDays.filter { $0.isStrengthDay }.count
            )
        }
    }

    func applying(_ rollover: Rollover) -> Self {
        Self(
            aerobicMinutes: rollover.aerobicMinutes,
            aerobicTargetMinutes: aerobicTargetMinutes,
            strengthDays: rollover.strengthDays,
            strengthTargetDays: strengthTargetDays,
            validUntil: validUntil,
            rollovers: nil
        )
    }

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.com.nas.activityapp")?
            .appendingPathComponent("widget-progress.json")
    }

    static func load() -> Self? {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url)
        else {
            return nil
        }

        return try? JSONDecoder().decode(Self.self, from: data)
    }

    func saveIfChanged() -> Bool {
        guard Self.load() != self, let url = Self.fileURL else {
            return false
        }

        do {
            let data = try JSONEncoder().encode(self)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
