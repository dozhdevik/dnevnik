import Foundation

enum DateUtils {
    static let calendarRU: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "ru_RU")
        cal.firstWeekday = 2 // Monday
        cal.minimumDaysInFirstWeek = 1 // Matches Java WeekFields.of(Locale("ru", "RU"))
        return cal
    }()

    static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let ruShortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMM"
        return f
    }()

    static let ruFullDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM"
        return f
    }()

    static let ruWeekdayShortFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "EE"
        return f
    }()

    static let ruWeekdayFullFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "EEEE"
        return f
    }()

    static let ruMonthYearFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "LLLL yyyy"
        return f
    }()

    private static let dateCacheLock = NSLock()
    private static var dateCache: [String: Date] = [:]

    static func parseDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let key = trimmed.count >= 10 ? String(trimmed.prefix(10)) : trimmed
        guard key.count == 10 else { return nil }

        dateCacheLock.lock()
        if let cached = dateCache[key] {
            dateCacheLock.unlock()
            return cached
        }
        dateCacheLock.unlock()

        let bytes = Array(key.utf8)
        let parsed: Date?
        if bytes[4] == 45 && bytes[7] == 45, // '-'
           let y = asciiInt(bytes, 0, 4),
           let m = asciiInt(bytes, 5, 2),
           let d = asciiInt(bytes, 8, 2),
           (1...12).contains(m), (1...31).contains(d) {
            parsed = makeDate(year: y, month: m, day: d)
        } else if bytes[2] == 46 && bytes[5] == 46, // '.'
                  let d = asciiInt(bytes, 0, 2),
                  let m = asciiInt(bytes, 3, 2),
                  let y = asciiInt(bytes, 6, 4),
                  (1...12).contains(m), (1...31).contains(d) {
            parsed = makeDate(year: y, month: m, day: d)
        } else {
            parsed = nil
        }

        if let parsed {
            dateCacheLock.lock()
            if dateCache.count > 1000 { dateCache.removeAll(keepingCapacity: true) }
            dateCache[key] = parsed
            dateCacheLock.unlock()
        }
        return parsed
    }

    private static func asciiInt(_ bytes: [UInt8], _ start: Int, _ length: Int) -> Int? {
        var result = 0
        for i in start..<(start + length) {
            let b = bytes[i]
            guard b >= 48 && b <= 57 else { return nil }
            result = result * 10 + Int(b - 48)
        }
        return result
    }

    static func parseTime(_ raw: String?) -> String {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return ""
        }
        // Formats: "2026-12-22T08:30:00", "2026-12-22 08:30:00", "08:30:00", "08:30"
        if let tRange = raw.range(of: "T") {
            let tail = String(raw[tRange.upperBound...])
            if tail.count >= 5 {
                return String(tail.prefix(5))
            }
        }
        if let spaceIdx = raw.firstIndex(of: " ") {
            let tail = String(raw[raw.index(after: spaceIdx)...])
            if tail.count >= 5, tail.contains(":") {
                return String(tail.prefix(5))
            }
        }
        if raw.count >= 5 && raw[raw.index(raw.startIndex, offsetBy: 2)] == ":" {
            return String(raw.prefix(5))
        }
        return raw
    }

    static func isoString(_ date: Date) -> String {
        isoDateFormatter.string(from: startOfDay(date))
    }

    static func startOfDay(_ date: Date) -> Date {
        calendarRU.startOfDay(for: date)
    }

    static func makeDate(year: Int, month: Int, day: Int) -> Date {
        var comps = DateComponents()
        comps.calendar = calendarRU
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return startOfDay(calendarRU.date(from: comps) ?? Date())
    }

    static func addingDays(_ days: Int, to date: Date) -> Date {
        startOfDay(calendarRU.date(byAdding: .day, value: days, to: startOfDay(date)) ?? date)
    }

    static func addingWeeks(_ weeks: Int, to date: Date) -> Date {
        addingDays(weeks * 7, to: date)
    }

    static func isSameDay(_ a: Date, _ b: Date) -> Bool {
        calendarRU.isDate(a, inSameDayAs: b)
    }

    /// Weekday index: 1 = Monday ... 7 = Sunday
    static func isoWeekday(_ date: Date) -> Int {
        let wd = calendarRU.component(.weekday, from: date) // 1 = Sun, 2 = Mon, ...
        return wd == 1 ? 7 : wd - 1
    }

    static func mondayOfWeek(containing date: Date) -> Date {
        let delta = 1 - isoWeekday(date)
        return addingDays(delta, to: date)
    }

    static func previousOrSameWeekday(_ targetIsoWeekday: Int, from date: Date) -> Date {
        let current = isoWeekday(date)
        var diff = current - targetIsoWeekday
        if diff < 0 { diff += 7 }
        return addingDays(-diff, to: date)
    }

    static func nextOrSameWeekday(_ targetIsoWeekday: Int, from date: Date) -> Date {
        let current = isoWeekday(date)
        var diff = targetIsoWeekday - current
        if diff < 0 { diff += 7 }
        return addingDays(diff, to: date)
    }

    static func daysBetween(_ from: Date, _ to: Date) -> Int {
        calendarRU.dateComponents([.day], from: startOfDay(from), to: startOfDay(to)).day ?? 0
    }

    /// Matches Java `Epgu.week(LocalDate)`: `wwyyyy` with Locale("ru", "RU")
    static func epguWeekCode(_ date: Date) -> String {
        let week = calendarRU.component(.weekOfYear, from: date)
        let year = calendarRU.component(.yearForWeekOfYear, from: date)
        return String(format: "%02d%04d", week, year)
    }

    static func epguWeekCodes(from start: Date, to end: Date) -> [String] {
        let s = startOfDay(start)
        let e = startOfDay(end)
        guard e >= s else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        var cur = s
        while cur <= e {
            let code = epguWeekCode(cur)
            if seen.insert(code).inserted {
                result.append(code)
            }
            cur = addingDays(1, to: cur)
        }
        return result
    }

    static func schoolYearStart(for date: Date = Date()) -> Int {
        let month = calendarRU.component(.month, from: date)
        let year = calendarRU.component(.year, from: date)
        return month >= 9 ? year : year - 1
    }

    static func dayTitle(_ date: Date, relativeTo today: Date = Date()) -> String {
        if isSameDay(date, today) { return "Сегодня" }
        if isSameDay(date, addingDays(1, to: today)) { return "Завтра" }
        if isSameDay(date, addingDays(-1, to: today)) { return "Вчера" }
        let s = ruFullDateFormatter.string(from: date)
        return s
    }

    static func weekdayShort(_ date: Date) -> String {
        let raw = ruWeekdayShortFormatter.string(from: date).replacingOccurrences(of: ".", with: "")
        return raw.prefix(1).uppercased() + raw.dropFirst()
    }

    static func weekdayFull(_ date: Date) -> String {
        let raw = ruWeekdayFullFormatter.string(from: date)
        return raw.prefix(1).uppercased() + raw.dropFirst()
    }

    static func shortRange(_ from: Date, _ to: Date) -> String {
        "\(ruShortDateFormatter.string(from: from)) – \(ruShortDateFormatter.string(from: to))"
    }

    static func minutesToHHMM(_ minutes: Int) -> String {
        let clamped = max(0, min(23 * 60 + 59, minutes))
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    static func hhmmToMinutes(_ str: String) -> Int? {
        let parts = str.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return h * 60 + m
    }

    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let absN = abs(n) % 100
        let last = absN % 10
        if absN >= 11 && absN <= 19 { return many }
        if last == 1 { return one }
        if last >= 2 && last <= 4 { return few }
        return many
    }
}
