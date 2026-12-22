import Foundation

/// Exact port of `SchoolYear.java` — quarters, trimesters, halves, modules (5+1), and custom dates.
enum SchoolYearSystem: Int, CaseIterable, Identifiable, Codable {
    case quarters = 0
    case trimesters = 1
    case halves = 2
    case modules = 3
    case custom = 4

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .quarters: return "Четверти"
        case .trimesters: return "Триместры"
        case .halves: return "Полугодия (семестры)"
        case .modules: return "Модули 5+1"
        case .custom: return "Свои даты"
        }
    }

    var hint: String {
        switch self {
        case .quarters: return "4 периода, каникулы осенью, зимой и весной"
        case .trimesters: return "3 периода, есть короткие февральские каникулы"
        case .halves: return "2 периода — старшие классы, колледжи, вузы"
        case .modules: return "5 недель учёбы, неделя отдыха"
        case .custom: return "Периоды делятся по твоим каникулам"
        }
    }

    var periodUnit: String {
        switch self {
        case .quarters: return "четверть"
        case .trimesters: return "триместр"
        case .halves: return "полугодие"
        case .modules: return "модуль"
        case .custom: return "период"
        }
    }

    struct Period: Identifiable, Hashable {
        let id: String
        let name: String
        let from: Date
        let to: Date

        var rangeText: String {
            DateUtils.shortRange(from, to)
        }

        func contains(_ date: Date) -> Bool {
            let d = DateUtils.startOfDay(date)
            return d >= from && d <= to
        }
    }

    func breaks(schoolYear sy: Int) -> [HolidaySpan] {
        switch self {
        case .trimesters: return Self.trimesterBreaks(sy)
        case .modules: return Self.moduleBreaks(sy)
        case .custom: return []
        case .quarters, .halves: return Self.quarterBreaks(sy)
        }
    }

    func periods(schoolYear sy: Int, customHolidays: [HolidaySpan] = []) -> [Period] {
        let start = DateUtils.makeDate(year: sy, month: 9, day: 1)
        let end = DateUtils.makeDate(year: sy + 1, month: 5, day: 31)

        if self == .trimesters {
            return [
                Period(id: "t1", name: "1 триместр", from: start, to: DateUtils.makeDate(year: sy, month: 11, day: 30)),
                Period(id: "t2", name: "2 триместр", from: DateUtils.makeDate(year: sy, month: 12, day: 1), to: DateUtils.addingDays(-1, to: DateUtils.makeDate(year: sy + 1, month: 3, day: 1))),
                Period(id: "t3", name: "3 триместр", from: DateUtils.makeDate(year: sy + 1, month: 3, day: 1), to: end),
            ]
        }

        if self == .halves {
            return [
                Period(id: "h1", name: "1 полугодие", from: start, to: DateUtils.makeDate(year: sy, month: 12, day: 31)),
                Period(id: "h2", name: "2 полугодие", from: DateUtils.makeDate(year: sy + 1, month: 1, day: 1), to: end),
            ]
        }

        var br: [HolidaySpan]
        if self == .modules {
            br = Self.moduleBreaks(sy)
        } else if self == .custom {
            br = customHolidays.filter { $0.dayCount >= 4 && $0.from > start && $0.to < end }
            if br.isEmpty {
                return [
                    Period(id: "h1", name: "1 полугодие", from: start, to: DateUtils.makeDate(year: sy, month: 12, day: 31)),
                    Period(id: "h2", name: "2 полугодие", from: DateUtils.makeDate(year: sy + 1, month: 1, day: 1), to: end),
                ]
            }
        } else {
            br = Self.quarterBreaks(sy)
        }

        br.sort { $0.from < $1.from }
        var out: [Period] = []
        var cursor = start
        var idx = 1
        for span in br {
            if span.from <= cursor || span.from > end {
                if span.to > cursor && span.from <= end {
                    cursor = DateUtils.addingDays(1, to: span.to)
                }
                continue
            }
            out.append(Period(id: "p\(idx)", name: "\(idx) \(periodUnit)", from: cursor, to: DateUtils.addingDays(-1, to: span.from)))
            idx += 1
            cursor = DateUtils.addingDays(1, to: span.to)
        }
        if cursor <= end {
            out.append(Period(id: "p\(idx)", name: "\(idx) \(periodUnit)", from: cursor, to: end))
        }
        return out
    }

    func currentPeriodIndex(for today: Date = Date(), customHolidays: [HolidaySpan] = []) -> Int {
        let sy = DateUtils.schoolYearStart(for: today)
        let list = periods(schoolYear: sy, customHolidays: customHolidays)
        for (i, p) in list.enumerated() {
            if p.contains(today) { return i + 1 }
        }
        for (i, p) in list.enumerated().reversed() {
            if p.to < DateUtils.startOfDay(today) { return i + 1 }
        }
        return 0
    }

    private static func winterEnd(_ nextYear: Int) -> Date {
        DateUtils.nextOrSameWeekday(7, from: DateUtils.makeDate(year: nextYear, month: 1, day: 8))
    }

    private static func quarterBreaks(_ y: Int) -> [HolidaySpan] {
        let n = y + 1
        let autumn = DateUtils.previousOrSameWeekday(6, from: DateUtils.makeDate(year: y, month: 10, day: 31))
        let spring = DateUtils.previousOrSameWeekday(6, from: DateUtils.makeDate(year: n, month: 3, day: 31))
        return [
            HolidaySpan(id: "auto_autumn_\(y)", name: "Осенние каникулы", from: autumn, to: DateUtils.addingDays(8, to: autumn)),
            HolidaySpan(id: "auto_winter_\(y)", name: "Зимние каникулы", from: DateUtils.makeDate(year: y, month: 12, day: 29), to: winterEnd(n)),
            HolidaySpan(id: "auto_spring_\(y)", name: "Весенние каникулы", from: spring, to: DateUtils.addingDays(8, to: spring)),
            HolidaySpan(id: "auto_summer_\(y)", name: "Летние каникулы", from: DateUtils.makeDate(year: n, month: 6, day: 1), to: DateUtils.makeDate(year: n, month: 8, day: 31)),
        ]
    }

    private static func trimesterBreaks(_ y: Int) -> [HolidaySpan] {
        let n = y + 1
        let autumn = DateUtils.previousOrSameWeekday(6, from: DateUtils.makeDate(year: y, month: 11, day: 4))
        let feb = DateUtils.previousOrSameWeekday(6, from: DateUtils.makeDate(year: n, month: 2, day: 23))
        let spring = DateUtils.previousOrSameWeekday(6, from: DateUtils.makeDate(year: n, month: 4, day: 30))
        return [
            HolidaySpan(id: "auto_t_autumn_\(y)", name: "Осенние каникулы", from: autumn, to: DateUtils.addingDays(8, to: autumn)),
            HolidaySpan(id: "auto_t_winter_\(y)", name: "Зимние каникулы", from: DateUtils.makeDate(year: y, month: 12, day: 29), to: winterEnd(n)),
            HolidaySpan(id: "auto_t_feb_\(y)", name: "Февральские каникулы", from: feb, to: DateUtils.addingDays(8, to: feb)),
            HolidaySpan(id: "auto_t_spring_\(y)", name: "Весенние каникулы", from: spring, to: DateUtils.addingDays(8, to: spring)),
            HolidaySpan(id: "auto_t_summer_\(y)", name: "Летние каникулы", from: DateUtils.makeDate(year: n, month: 6, day: 1), to: DateUtils.makeDate(year: n, month: 8, day: 31)),
        ]
    }

    private static func moduleBreaks(_ y: Int) -> [HolidaySpan] {
        var list: [HolidaySpan] = []
        let summer = DateUtils.makeDate(year: y + 1, month: 6, day: 1)
        var study = DateUtils.previousOrSameWeekday(1, from: DateUtils.makeDate(year: y, month: 9, day: 1))
        let winterFrom = DateUtils.makeDate(year: y, month: 12, day: 29)
        let winterTo = winterEnd(y + 1)
        var winterDone = false
        var k = 1
        while k < 12 {
            let bFrom = DateUtils.addingWeeks(5, to: study)
            if !winterDone && DateUtils.addingDays(6, to: bFrom) >= DateUtils.makeDate(year: y, month: 12, day: 22) {
                let from = (bFrom < winterFrom && bFrom > DateUtils.makeDate(year: y, month: 12, day: 14))
                    ? DateUtils.addingDays(-2, to: bFrom)
                    : winterFrom
                list.append(HolidaySpan(id: "auto_m_winter_\(y)", name: "Зимние каникулы", from: from, to: winterTo))
                study = DateUtils.addingDays(1, to: winterTo)
                winterDone = true
                k += 1
                continue
            }
            if bFrom >= DateUtils.addingDays(-10, to: summer) { break }
            list.append(HolidaySpan(
                id: "auto_m_\(k)_\(y)",
                name: "Каникулы после \(k) модуля",
                from: DateUtils.addingDays(-2, to: bFrom),
                to: DateUtils.addingDays(6, to: bFrom)
            ))
            study = DateUtils.addingWeeks(1, to: bFrom)
            k += 1
        }
        list.append(HolidaySpan(id: "auto_m_summer_\(y)", name: "Летние каникулы", from: summer, to: DateUtils.makeDate(year: y + 1, month: 8, day: 31)))
        return list
    }
}
