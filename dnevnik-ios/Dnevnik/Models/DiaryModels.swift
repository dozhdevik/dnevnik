import Foundation

struct AttachmentItem: Identifiable, Codable, Hashable {
    var id: String { url + title }
    let title: String
    let url: String
}

struct LessonMark: Identifiable, Codable, Hashable {
    var id: String
    let value: String
    let weight: Int
    let comment: String
    let workKind: String

    init(id: String = UUID().uuidString, value: String, weight: Int = 1, comment: String = "", workKind: String = "") {
        self.id = id
        self.value = value
        self.weight = max(1, weight)
        self.comment = comment
        self.workKind = workKind
    }
}

struct LessonItem: Identifiable, Codable, Hashable {
    var id: String
    let dateISO: String
    let startTime: String
    let endTime: String
    let subject: String
    let room: String
    let teacher: String
    let isDistant: Bool
    let isCancelled: Bool
    let isReplaced: Bool
    let homeworkText: String
    let homeworkId: String?
    let attachments: [AttachmentItem]
    let marks: [LessonMark]
    var number: Int
    var isExtra: Bool = false
    var extraLessonId: String? = nil

    init(
        id: String,
        dateISO: String,
        startTime: String,
        endTime: String,
        subject: String,
        room: String,
        teacher: String,
        isDistant: Bool,
        isCancelled: Bool,
        isReplaced: Bool,
        homeworkText: String,
        homeworkId: String?,
        attachments: [AttachmentItem],
        marks: [LessonMark],
        number: Int,
        isExtra: Bool = false,
        extraLessonId: String? = nil
    ) {
        self.id = id
        self.dateISO = dateISO
        self.startTime = startTime
        self.endTime = endTime
        self.subject = subject
        self.room = room
        self.teacher = teacher
        self.isDistant = isDistant
        self.isCancelled = isCancelled
        self.isReplaced = isReplaced
        self.homeworkText = homeworkText
        self.homeworkId = homeworkId
        self.attachments = attachments
        self.marks = marks
        self.number = number
        self.isExtra = isExtra
        self.extraLessonId = extraLessonId
    }

    enum CodingKeys: String, CodingKey {
        case id, dateISO, startTime, endTime, subject, room, teacher
        case isDistant, isCancelled, isReplaced, homeworkText, homeworkId
        case attachments, marks, number, isExtra, extraLessonId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        dateISO = try c.decode(String.self, forKey: .dateISO)
        startTime = try c.decode(String.self, forKey: .startTime)
        endTime = try c.decode(String.self, forKey: .endTime)
        subject = try c.decode(String.self, forKey: .subject)
        room = try c.decode(String.self, forKey: .room)
        teacher = try c.decode(String.self, forKey: .teacher)
        isDistant = try c.decode(Bool.self, forKey: .isDistant)
        isCancelled = try c.decode(Bool.self, forKey: .isCancelled)
        isReplaced = try c.decode(Bool.self, forKey: .isReplaced)
        homeworkText = try c.decode(String.self, forKey: .homeworkText)
        homeworkId = try c.decodeIfPresent(String.self, forKey: .homeworkId)
        attachments = try c.decodeIfPresent([AttachmentItem].self, forKey: .attachments) ?? []
        marks = try c.decodeIfPresent([LessonMark].self, forKey: .marks) ?? []
        number = try c.decode(Int.self, forKey: .number)
        isExtra = try c.decodeIfPresent(Bool.self, forKey: .isExtra) ?? false
        extraLessonId = try c.decodeIfPresent(String.self, forKey: .extraLessonId)
    }

    var shortSubject: String {
        SubjectAliases.short(subject)
    }

    var date: Date? {
        DateUtils.parseDate(dateISO)
    }
}

struct ExtraLesson: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var location: String
    var teacher: String
    var note: String
    var startTime: String
    var endTime: String
    var isDistant: Bool
    var isRecurring: Bool
    var weekdays: Set<Int> // ISO weekdays: 1 = Mon ... 7 = Sun
    var dateISO: String    // Used when isRecurring == false

    init(
        id: String = "extra_\(UUID().uuidString)",
        title: String,
        location: String = "",
        teacher: String = "",
        note: String = "",
        startTime: String,
        endTime: String,
        isDistant: Bool = false,
        isRecurring: Bool = true,
        weekdays: Set<Int> = [],
        dateISO: String = DateUtils.isoString(Date())
    ) {
        self.id = id
        self.title = title
        self.location = location
        self.teacher = teacher
        self.note = note
        self.startTime = startTime
        self.endTime = endTime
        self.isDistant = isDistant
        self.isRecurring = isRecurring
        self.weekdays = weekdays
        self.dateISO = dateISO
    }

    func occurs(on date: Date) -> Bool {
        if isRecurring {
            return weekdays.contains(DateUtils.isoWeekday(date))
        }
        return dateISO == DateUtils.isoString(date)
    }

    func toLessonItem(for date: Date) -> LessonItem {
        let iso = DateUtils.isoString(date)
        let displayRoom = location.isEmpty ? (isDistant ? "Онлайн" : "") : location
        return LessonItem(
            id: "\(id)_\(iso)",
            dateISO: iso,
            startTime: startTime,
            endTime: endTime,
            subject: title,
            room: displayRoom,
            teacher: teacher,
            isDistant: isDistant,
            isCancelled: false,
            isReplaced: false,
            homeworkText: note,
            homeworkId: nil,
            attachments: [],
            marks: [],
            number: 0,
            isExtra: true,
            extraLessonId: id
        )
    }

    var scheduleSummary: String {
        let timeText = endTime.isEmpty ? startTime : "\(startTime)–\(endTime)"
        if isRecurring {
            let names = ["", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
            let sorted = weekdays.sorted().filter { (1...7).contains($0) }
            let daysText: String
            if sorted.count == 7 {
                daysText = "Каждый день"
            } else if sorted == [1, 2, 3, 4, 5] {
                daysText = "Будни"
            } else if sorted == [6, 7] {
                daysText = "Выходные"
            } else {
                daysText = sorted.map { names[$0] }.joined(separator: ", ")
            }
            return daysText.isEmpty ? timeText : "\(daysText) · \(timeText)"
        } else if let d = DateUtils.parseDate(dateISO) {
            return "\(DateUtils.ruShortDateFormatter.string(from: d)) · \(timeText)"
        }
        return timeText
    }
}

struct HomeworkItem: Identifiable, Codable, Hashable {
    var id: String
    let subject: String
    let text: String
    let dueDateISO: String
    let assignedDateISO: String
    var isDone: Bool
    var isDeleted: Bool
    var isManual: Bool
    let lessonId: String
    let attachments: [AttachmentItem]

    var dueDate: Date? {
        DateUtils.parseDate(dueDateISO)
    }

    var shortSubject: String {
        SubjectAliases.short(subject)
    }
}

struct GradeEntry: Identifiable, Codable, Hashable {
    var id: String
    let value: String
    let weight: Int
    let dateISO: String
    let workKind: String
    let comment: String
    let periodId: String
    let periodName: String
    var isManual: Bool
    var isHypothetical: Bool = false

    var date: Date? {
        DateUtils.parseDate(dateISO)
    }

    /// Splits combined marks like "3/2" into individual parts (3.2 fix).
    var splitValues: [String] {
        let parts = value
            .replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? [value] : parts
    }
}

enum FinalMarkKind: String, Codable, Hashable {
    case quarter
    case trimester
    case module
    case half
    case year
    case oge
    case ege
    case extra
}

struct FinalMarkEntry: Identifiable, Codable, Hashable {
    var id: String
    let value: String
    let kind: FinalMarkKind
    let number: Int?
    let periodId: String
    let title: String
    let comment: String
    let dateISO: String

    init(
        id: String = UUID().uuidString,
        value: String,
        kind: FinalMarkKind,
        number: Int? = nil,
        periodId: String = "",
        title: String,
        comment: String = "",
        dateISO: String = ""
    ) {
        self.id = id
        self.value = value
        self.kind = kind
        self.number = number
        self.periodId = periodId
        self.title = title
        self.comment = comment
        self.dateISO = dateISO
    }
}

struct SubjectGrades: Identifiable, Codable, Hashable {
    var id: String { name.lowercased() }
    let name: String
    var marks: [GradeEntry]
    var periodMark: String
    var yearMark: String
    var serverAverage: String
    var finalMarks: [FinalMarkEntry] = []

    var shortName: String {
        SubjectAliases.short(name)
    }

    init(
        name: String,
        marks: [GradeEntry],
        periodMark: String,
        yearMark: String,
        serverAverage: String,
        finalMarks: [FinalMarkEntry] = []
    ) {
        self.name = name
        self.marks = marks
        self.periodMark = periodMark
        self.yearMark = yearMark
        self.serverAverage = serverAverage
        self.finalMarks = finalMarks
    }

    enum CodingKeys: String, CodingKey {
        case name, marks, periodMark, yearMark, serverAverage, finalMarks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        marks = try c.decodeIfPresent([GradeEntry].self, forKey: .marks) ?? []
        periodMark = try c.decodeIfPresent(String.self, forKey: .periodMark) ?? ""
        yearMark = try c.decodeIfPresent(String.self, forKey: .yearMark) ?? ""
        serverAverage = try c.decodeIfPresent(String.self, forKey: .serverAverage) ?? ""
        finalMarks = try c.decodeIfPresent([FinalMarkEntry].self, forKey: .finalMarks) ?? []
    }
}

struct SchoolProfile: Codable, Hashable {
    var studentId: String
    var fullName: String
    var className: String
    var role: String
    var regionCode: String
    var schoolYear: Int
    var periods: [ServerPeriod]

    static let demo = SchoolProfile(
        studentId: "demo",
        fullName: "Александр Смирнов",
        className: "10А класс",
        role: "STUDENT",
        regionCode: "demo",
        schoolYear: DateUtils.schoolYearStart(),
        periods: []
    )
}

struct ServerPeriod: Identifiable, Codable, Hashable {
    var id: String
    let title: String
    let startISO: String
    let endISO: String
}

struct BellSlot: Identifiable, Codable, Hashable {
    var id: Int { number }
    var number: Int
    var startMinutes: Int
    var endMinutes: Int

    var rangeText: String {
        "\(DateUtils.minutesToHHMM(startMinutes))–\(DateUtils.minutesToHHMM(endMinutes))"
    }

    static let defaultSlots: [BellSlot] = [
        BellSlot(number: 1, startMinutes: 8 * 60 + 30, endMinutes: 9 * 60 + 15),
        BellSlot(number: 2, startMinutes: 9 * 60 + 25, endMinutes: 10 * 60 + 10),
        BellSlot(number: 3, startMinutes: 10 * 60 + 25, endMinutes: 11 * 60 + 10),
        BellSlot(number: 4, startMinutes: 11 * 60 + 25, endMinutes: 12 * 60 + 10),
        BellSlot(number: 5, startMinutes: 12 * 60 + 25, endMinutes: 13 * 60 + 10),
        BellSlot(number: 6, startMinutes: 13 * 60 + 20, endMinutes: 14 * 60 + 5),
        BellSlot(number: 7, startMinutes: 14 * 60 + 15, endMinutes: 15 * 60 + 0),
    ]
}

struct HolidaySpan: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var fromISO: String
    var toISO: String
    var isCustom: Bool

    init(id: String = UUID().uuidString, name: String, from: Date, to: Date, isCustom: Bool = false) {
        self.id = id
        self.name = name
        self.fromISO = DateUtils.isoString(from)
        self.toISO = DateUtils.isoString(to)
        self.isCustom = isCustom
    }

    var from: Date { DateUtils.parseDate(fromISO) ?? Date() }
    var to: Date { DateUtils.parseDate(toISO) ?? Date() }
    var dayCount: Int { max(1, DateUtils.daysBetween(from, to) + 1) }

    func contains(_ date: Date) -> Bool {
        let d = DateUtils.startOfDay(date)
        return d >= from && d <= to
    }

    var rangeText: String {
        DateUtils.isSameDay(from, to)
            ? DateUtils.ruShortDateFormatter.string(from: from)
            : DateUtils.shortRange(from, to)
    }
}

struct EpguSession: Codable {
    var deviceId: String
    var entToken: String
    var secret: String
    var timestamp: String
    var state: String
    var userId: String
    var sessionId: String
    var accessToken: String
    var refreshToken: String

    var isValid: Bool {
        !userId.isEmpty && (!sessionId.isEmpty || !accessToken.isEmpty)
    }
}

struct PendingEpguAuth: Codable {
    let deviceId: String
    let entToken: String
    let secret: String
    let timestamp: String
    let state: String
    let codeVerifier: String
    let authURL: String
}

enum SubjectAliases {
    private static let exactMap: [String: String] = [
        "алгебра и начала математического анализа": "Алгебра",
        "алгебра": "Алгебра",
        "геометрия": "Геометрия",
        "вероятность и статистика": "ВиС",
        "русский язык": "Русский",
        "литература": "Литература",
        "иностранный язык английский": "Английский",
        "иностранный язык английский язык": "Английский",
        "английский язык": "Английский",
        "немецкий язык": "Немецкий",
        "иностранный язык немецкий": "Немецкий",
        "французский язык": "Французский",
        "иностранный язык французский": "Французский",
        "физическая культура": "Физкультура",
        "физкультура": "Физкультура",
        "основы безопасности и защиты родины": "ОБЗР",
        "основы безопасности жизнедеятельности": "ОБЖ",
        "обзр": "ОБЗР",
        "обж": "ОБЖ",
        "труд технология": "Труд",
        "труд": "Труд",
        "технология": "Труд",
        "изобразительное искусство": "ИЗО",
        "разговоры о важном": "РоВ",
        "индивидуальный проект": "Проект",
        "родной язык русский": "Родной",
        "родная литература": "Родная",
        "информатика": "Информатика",
        "обществознание": "Обществознание",
        "история": "История",
        "биология": "Биология",
        "физика": "Физика",
        "химия": "Химия",
        "география": "География",
        "математика": "Математика",
        "музыка": "Музыка",
        "астрономия": "Астрономия",
        "экономика": "Экономика",
        "право": "Право",
        "черчение": "Черчение",
    ]

    private static let ultraShort: [String: String] = [
        "алгебра": "Алг",
        "геометрия": "Геом",
        "русский": "Рус",
        "русский язык": "Рус",
        "литература": "Лит",
        "английский": "Англ",
        "немецкий": "Нем",
        "французский": "Франц",
        "физкультура": "Физра",
        "информатика": "Инф",
        "история": "Ист",
        "обществознание": "Общ",
        "общество": "Общ",
        "биология": "Био",
        "химия": "Хим",
        "физика": "Физ",
        "география": "Геогр",
        "математика": "Мат",
        "музыка": "Муз",
        "труд": "Труд",
        "технология": "Техн",
        "изо": "ИЗО",
        "вис": "ВиС",
        "обзр": "ОБЗР",
        "обж": "ОБЖ",
        "ров": "РоВ",
        "астрономия": "Астр",
        "экономика": "Экон",
        "право": "Право",
        "черчение": "Черч",
        "проект": "ИП",
        "родной": "Родн",
        "родная": "Родн",
    ]

    private static func cleanKey(_ subject: String) -> String {
        subject
            .lowercased()
            .replacingOccurrences(of: "(", with: " ")
            .replacingOccurrences(of: ")", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .replacingOccurrences(of: ",", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private static func stripParentheses(_ subject: String) -> String {
        let stripped = subject.replacingOccurrences(
            of: #"\s*\([^)]*\)"#,
            with: "",
            options: .regularExpression
        )
        let trimmed = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? subject.trimmingCharacters(in: .whitespacesAndNewlines) : trimmed
    }

    /// Single-word readable name for Final Grades table (e.g. "Вероятность и статистика" -> "ВиС").
    static func oneWord(_ subject: String) -> String {
        let key = cleanKey(subject)
        if let mapped = exactMap[key] { return mapped }

        if key.contains("основы безопасности и защиты") || key.contains("обзр") { return "ОБЗР" }
        if key.contains("основы безопасности жизнедеят") || key.contains("обж") { return "ОБЖ" }
        if key.contains("вероятность и статистик") { return "ВиС" }
        if key.contains("труд") { return "Труд" }
        if key.contains("физическая культура") || key.contains("физкультур") { return "Физкультура" }
        if key.contains("алгебра") { return "Алгебра" }
        if key.contains("геометрия") { return "Геометрия" }
        if key.contains("английск") { return "Английский" }
        if key.contains("немецк") { return "Немецкий" }
        if key.contains("французск") { return "Французский" }
        if key.contains("изобразительн") { return "ИЗО" }
        if key.contains("разговоры о важном") { return "РоВ" }
        if key.contains("информатик") { return "Информатика" }
        if key.contains("обществознан") { return "Обществознание" }

        let base = stripParentheses(subject)
        if let first = base.split(whereSeparator: { $0.isWhitespace }).first {
            let word = String(first)
            return word.prefix(1).uppercased() + word.dropFirst()
        }
        return base
    }

    static func normalized(_ subject: String) -> String {
        oneWord(subject)
    }

    /// Clean 3-5 letter abbreviation for droplets (no broken parentheses or ellipses).
    static func short(_ subject: String) -> String {
        let norm = oneWord(subject)
        let key = norm.lowercased()
        if let s = ultraShort[key] { return s }

        let clean = stripParentheses(norm)
        let firstWord = clean.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? clean
        let wKey = firstWord.lowercased()
        if let s = ultraShort[wKey] { return s }

        if firstWord.count <= 5 {
            return firstWord
        }
        let prefix = String(firstWord.prefix(4))
        return prefix.prefix(1).uppercased() + prefix.dropFirst()
    }
}
