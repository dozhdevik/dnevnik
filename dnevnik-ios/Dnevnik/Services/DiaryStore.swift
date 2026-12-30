import Foundation
import SwiftUI

enum AppAccent: String, CaseIterable, Identifiable, Codable {
    case ocean = "Океан"
    case indigo = "Индиго"
    case emerald = "Мята"
    case coral = "Коралл"
    case amber = "Янтарь"
    case graphite = "Графит"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .ocean: return Color(red: 0.14, green: 0.56, blue: 0.98)
        case .indigo: return Color(red: 0.36, green: 0.39, blue: 0.96)
        case .emerald: return Color(red: 0.12, green: 0.72, blue: 0.54)
        case .coral: return Color(red: 0.96, green: 0.38, blue: 0.36)
        case .amber: return Color(red: 0.95, green: 0.62, blue: 0.14)
        case .graphite: return Color(red: 0.52, green: 0.56, blue: 0.64)
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable, Codable {
    case system = "Система"
    case light = "Светлая"
    case dark = "Тёмная"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

private struct PersistedState: Codable {
    var profile: SchoolProfile?
    var lessons: [LessonItem]
    var homework: [HomeworkItem]
    var grades: [SubjectGrades]
    var doneHomeworkIDs: Set<String>
    var deletedHomeworkIDs: Set<String>
    var manualHomework: [HomeworkItem]
    var manualGrades: [String: [GradeEntry]]
    var bellsByWeekday: [Int: [BellSlot]]
    var customHolidays: [HolidaySpan]
    var extraLessons: [ExtraLesson] = []
    var lastSync: Date?
    var gradeScaleRaw: Int
    var sourceGradeScaleRaw: Int
    var schoolYearSystemRaw: Int
    var strictRounding: Bool
    var accentRaw: String
    var appearanceRaw: String
    var showGradeDroplets: Bool
    var hwReminderEnabled: Bool
    var hwReminderHour: Int
    var hwReminderMinute: Int
    var isDemoData: Bool

    enum CodingKeys: String, CodingKey {
        case profile, lessons, homework, grades, doneHomeworkIDs, deletedHomeworkIDs
        case manualHomework, manualGrades, bellsByWeekday, customHolidays, extraLessons
        case lastSync, gradeScaleRaw, sourceGradeScaleRaw, schoolYearSystemRaw, strictRounding
        case accentRaw, appearanceRaw, showGradeDroplets
        case hwReminderEnabled, hwReminderHour, hwReminderMinute, isDemoData
    }
}

extension PersistedState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try c.decodeIfPresent(SchoolProfile.self, forKey: .profile)
        lessons = try c.decodeIfPresent([LessonItem].self, forKey: .lessons) ?? []
        homework = try c.decodeIfPresent([HomeworkItem].self, forKey: .homework) ?? []
        grades = try c.decodeIfPresent([SubjectGrades].self, forKey: .grades) ?? []
        doneHomeworkIDs = try c.decodeIfPresent(Set<String>.self, forKey: .doneHomeworkIDs) ?? []
        deletedHomeworkIDs = try c.decodeIfPresent(Set<String>.self, forKey: .deletedHomeworkIDs) ?? []
        manualHomework = try c.decodeIfPresent([HomeworkItem].self, forKey: .manualHomework) ?? []
        manualGrades = try c.decodeIfPresent([String: [GradeEntry]].self, forKey: .manualGrades) ?? [:]
        bellsByWeekday = try c.decodeIfPresent([Int: [BellSlot]].self, forKey: .bellsByWeekday) ?? [:]
        customHolidays = try c.decodeIfPresent([HolidaySpan].self, forKey: .customHolidays) ?? []
        extraLessons = try c.decodeIfPresent([ExtraLesson].self, forKey: .extraLessons) ?? []
        lastSync = try c.decodeIfPresent(Date.self, forKey: .lastSync)
        gradeScaleRaw = try c.decodeIfPresent(Int.self, forKey: .gradeScaleRaw) ?? GradeScale.five.rawValue
        sourceGradeScaleRaw = try c.decodeIfPresent(Int.self, forKey: .sourceGradeScaleRaw) ?? GradeScale.five.rawValue
        schoolYearSystemRaw = try c.decodeIfPresent(Int.self, forKey: .schoolYearSystemRaw) ?? SchoolYearSystem.quarters.rawValue
        strictRounding = try c.decodeIfPresent(Bool.self, forKey: .strictRounding) ?? false
        accentRaw = try c.decodeIfPresent(String.self, forKey: .accentRaw) ?? AppAccent.ocean.rawValue
        appearanceRaw = try c.decodeIfPresent(String.self, forKey: .appearanceRaw) ?? AppAppearance.system.rawValue
        showGradeDroplets = try c.decodeIfPresent(Bool.self, forKey: .showGradeDroplets) ?? true
        hwReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .hwReminderEnabled) ?? false
        hwReminderHour = try c.decodeIfPresent(Int.self, forKey: .hwReminderHour) ?? 18
        hwReminderMinute = try c.decodeIfPresent(Int.self, forKey: .hwReminderMinute) ?? 0
        isDemoData = try c.decodeIfPresent(Bool.self, forKey: .isDemoData) ?? false
    }
}

@MainActor
final class DiaryStore: ObservableObject {
    @Published var profile: SchoolProfile?
    @Published var lessons: [LessonItem] = []
    @Published var homework: [HomeworkItem] = []
    @Published var grades: [SubjectGrades] = []
    @Published var doneHomeworkIDs: Set<String> = []
    @Published var deletedHomeworkIDs: Set<String> = []
    @Published var manualHomework: [HomeworkItem] = []
    @Published var manualGrades: [String: [GradeEntry]] = [:]
    @Published var bellsByWeekday: [Int: [BellSlot]] = [:]
    @Published var customHolidays: [HolidaySpan] = []
    @Published var extraLessons: [ExtraLesson] = []

    @Published var gradeScale: GradeScale = .five { didSet { save() } }
    @Published var sourceGradeScale: GradeScale = .five { didSet { save() } }
    @Published var schoolYearSystem: SchoolYearSystem = .quarters { didSet { save() } }
    @Published var strictRounding: Bool = false { didSet { save() } }
    @Published var accent: AppAccent = .ocean { didSet { save() } }
    @Published var appearance: AppAppearance = .system { didSet { save() } }
    @Published var showGradeDroplets: Bool = true { didSet { save() } }
    @Published var hwReminderEnabled: Bool = false { didSet { save(); rescheduleReminders() } }
    @Published var hwReminderHour: Int = 18 { didSet { save(); rescheduleReminders() } }
    @Published var hwReminderMinute: Int = 0 { didSet { save(); rescheduleReminders() } }

    /// Converts a raw mark from `sourceGradeScale` to the display `gradeScale`.
    func displayGrade(_ raw: String) -> String {
        gradeScale.convertValue(raw, from: sourceGradeScale)
    }

    /// Returns the original raw value if conversion changed it, otherwise `nil`.
    func originalGradeIfConverted(_ raw: String) -> String? {
        guard sourceGradeScale != gradeScale else { return nil }
        return displayGrade(raw) != raw ? raw : nil
    }

    @Published var session: EpguSession?
    @Published var isSyncing: Bool = false
    @Published var syncError: String?
    @Published var lastSync: Date?
    @Published var isDemoData: Bool = false
    @Published var showLoginSheet: Bool = false

    private var activeSyncTask: Task<Void, Never>?

    private var saveURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("dnevnik_state_v1.json")
    }

    init() {
        self.session = KeychainStore.loadSession()
        load()
        if session == nil && lessons.isEmpty {
            loadDemoData()
        }
    }

    var isSignedIn: Bool {
        session?.isValid == true
    }

    // MARK: - Computed Views

    var allHomework: [HomeworkItem] {
        var list = homework.map { item -> HomeworkItem in
            var copy = item
            copy.isDone = doneHomeworkIDs.contains(item.id)
            copy.isDeleted = deletedHomeworkIDs.contains(item.id)
            return copy
        }
        for m in manualHomework {
            var copy = m
            copy.isDone = doneHomeworkIDs.contains(m.id)
            copy.isDeleted = deletedHomeworkIDs.contains(m.id)
            list.append(copy)
        }
        // Dedupe exact matches (same normalized subject, due, text)
        var seen = Set<String>()
        return list.filter { item in
            let key = "\(item.shortSubject.lowercased())|\(item.dueDateISO)|\(item.text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))"
            if item.isManual { return true }
            return seen.insert(key).inserted
        }.sorted { ($0.dueDateISO, $0.subject) < ($1.dueDateISO, $1.subject) }
    }

    var activeHomework: [HomeworkItem] {
        allHomework.filter { !$0.isDeleted }
    }

    var trashedHomework: [HomeworkItem] {
        allHomework.filter { $0.isDeleted }
    }

    var mergedGrades: [SubjectGrades] {
        var map: [String: SubjectGrades] = [:]
        for sg in grades {
            map[sg.id] = sg
        }
        for (subjectName, entries) in manualGrades where !entries.isEmpty {
            let key = subjectName.lowercased()
            if var existing = map[key] {
                existing.marks.append(contentsOf: entries)
                existing.marks.sort { $0.dateISO < $1.dateISO }
                map[key] = existing
            } else {
                map[key] = SubjectGrades(name: subjectName, marks: entries.sorted { $0.dateISO < $1.dateISO }, periodMark: "", yearMark: "", serverAverage: "")
            }
        }
        return map.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func lessons(for date: Date) -> [LessonItem] {
        let iso = DateUtils.isoString(date)
        let school = lessons.filter { $0.dateISO == iso }
        let extra = extraLessons.filter { $0.occurs(on: date) }.map { $0.toLessonItem(for: date) }
        return (school + extra).sorted { a, b in
            let aStart = lessonTimeRange(a, date: date)?.start
            let bStart = lessonTimeRange(b, date: date)?.start
            if let aS = aStart, let bS = bStart, aS != bS {
                return aS < bS
            }
            if a.isExtra != b.isExtra {
                return !a.isExtra
            }
            if a.number != b.number {
                return a.number < b.number
            }
            return a.subject.localizedCaseInsensitiveCompare(b.subject) == .orderedAscending
        }
    }

    func homework(for lesson: LessonItem) -> [HomeworkItem] {
        if lesson.isExtra { return [] }
        let byId = activeHomework.filter { !$0.lessonId.isEmpty && $0.lessonId == lesson.id }
        if !byId.isEmpty { return byId }
        return activeHomework.filter {
            $0.dueDateISO == lesson.dateISO &&
            SubjectAliases.normalized($0.subject).lowercased() == SubjectAliases.normalized(lesson.subject).lowercased()
        }
    }

    func bellSlots(for isoWeekday: Int) -> [BellSlot] {
        bellsByWeekday[isoWeekday] ?? BellSlot.defaultSlots
    }

    func setBellSlots(_ slots: [BellSlot], for isoWeekday: Int) {
        bellsByWeekday[isoWeekday] = slots.sorted { $0.startMinutes < $1.startMinutes }
        save()
    }

    func resetBellSlots(for isoWeekday: Int) {
        bellsByWeekday.removeValue(forKey: isoWeekday)
        save()
    }

    /// Automatically extracts real bell timings from synced MySchool `student_lessons` per weekday.
    @discardableResult
    func syncBellsFromLessons(overwriteManual: Bool = false) -> Int {
        var updatedDays = 0
        var collected: [Int: [Int: (start: Int, end: Int)]] = [:]
        for lesson in lessons where !lesson.isCancelled {
            guard let date = lesson.date,
                  let s = DateUtils.hhmmToMinutes(lesson.startTime),
                  let e = DateUtils.hhmmToMinutes(lesson.endTime),
                  e > s else { continue }
            let wd = DateUtils.isoWeekday(date)
            if collected[wd]?[lesson.number] == nil {
                collected[wd, default: [:]][lesson.number] = (s, e)
            }
        }
        for (wd, slotsMap) in collected {
            if !overwriteManual && bellsByWeekday[wd] != nil { continue }
            let built = slotsMap.keys.sorted().compactMap { num -> BellSlot? in
                guard let t = slotsMap[num] else { return nil }
                return BellSlot(number: num, startMinutes: t.start, endMinutes: t.end)
            }
            if !built.isEmpty {
                bellsByWeekday[wd] = built
                updatedDays += 1
            }
        }
        if updatedDays > 0 { save() }
        return updatedDays
    }

    // MARK: - Live Lesson Highlight & Smart Home Day

    struct LessonFocus {
        enum Kind {
            case current // lesson is happening right now
            case next    // break or before school -> next upcoming lesson
        }
        let lessonId: String
        let kind: Kind
        let startMinutes: Int
        let endMinutes: Int
        let minutesLeft: Int
        let progress: Double // 0...1 during current lesson
    }

    func lessonTimeRange(_ lesson: LessonItem, date: Date) -> (start: Int, end: Int)? {
        if let s = DateUtils.hhmmToMinutes(lesson.startTime),
           let e = DateUtils.hhmmToMinutes(lesson.endTime), e > s {
            return (s, e)
        }
        let slots = bellSlots(for: DateUtils.isoWeekday(date))
        if let slot = slots.first(where: { $0.number == lesson.number }), slot.endMinutes > slot.startMinutes {
            return (slot.startMinutes, slot.endMinutes)
        }
        return nil
    }

    func currentMinuteOfDay(now: Date = Date()) -> Int {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: now)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    /// Returns which lesson on `date` (when `date` is today) should be highlighted as current or next.
    func lessonFocus(for date: Date, now: Date = Date()) -> LessonFocus? {
        guard DateUtils.isSameDay(date, now) else { return nil }
        let list = lessons(for: date).filter { !$0.isCancelled }
        guard !list.isEmpty else { return nil }
        let nowMin = currentMinuteOfDay(now: now)

        for lesson in list {
            guard let range = lessonTimeRange(lesson, date: date) else { continue }
            if nowMin >= range.start && nowMin < range.end {
                let dur = max(1, range.end - range.start)
                return LessonFocus(
                    lessonId: lesson.id,
                    kind: .current,
                    startMinutes: range.start,
                    endMinutes: range.end,
                    minutesLeft: max(1, range.end - nowMin),
                    progress: Double(nowMin - range.start) / Double(dur)
                )
            }
            if nowMin < range.start {
                return LessonFocus(
                    lessonId: lesson.id,
                    kind: .next,
                    startMinutes: range.start,
                    endMinutes: range.end,
                    minutesLeft: max(1, range.start - nowMin),
                    progress: 0
                )
            }
        }
        return nil
    }

    /// Returns today while lessons are active (or < 30 min after the last lesson ended), otherwise tomorrow.
    func homeDisplayInfo(now: Date = Date()) -> (date: Date, isTomorrow: Bool, lessonsEnded: Bool) {
        let today = DateUtils.startOfDay(now)
        let tomorrow = DateUtils.addingDays(1, to: today)
        let todayLessons = lessons(for: today).filter { !$0.isCancelled }
        guard !todayLessons.isEmpty else {
            return (tomorrow, true, false)
        }
        let nowMin = currentMinuteOfDay(now: now)
        let lastEnd = todayLessons.compactMap { lessonTimeRange($0, date: today)?.end }.max() ?? 0
        if lastEnd > 0 && nowMin >= lastEnd + 30 {
            return (tomorrow, true, true)
        }
        return (today, false, lastEnd > 0 && nowMin >= lastEnd)
    }

    func allHolidays(for date: Date = Date()) -> [HolidaySpan] {
        let sy = DateUtils.schoolYearStart(for: date)
        let auto = schoolYearSystem.breaks(schoolYear: sy)
        return (auto + customHolidays).sorted { $0.from < $1.from }
    }

    func holiday(on date: Date) -> HolidaySpan? {
        allHolidays(for: date).first { $0.contains(date) }
    }

    func addCustomHoliday(name: String, from: Date, to: Date) {
        let safeTo = max(from, to)
        customHolidays.append(HolidaySpan(name: name.isEmpty ? "Каникулы" : name, from: from, to: safeTo, isCustom: true))
        save()
    }

    func removeCustomHoliday(id: String) {
        customHolidays.removeAll { $0.id == id }
        save()
    }

    // MARK: - Extracurricular Lessons

    func extraLesson(withId id: String?) -> ExtraLesson? {
        guard let id else { return nil }
        return extraLessons.first { $0.id == id }
    }

    func addExtraLesson(_ lesson: ExtraLesson) {
        extraLessons.append(lesson)
        extraLessons.sort { ($0.startTime, $0.title) < ($1.startTime, $1.title) }
        save()
    }

    func updateExtraLesson(_ lesson: ExtraLesson) {
        guard let idx = extraLessons.firstIndex(where: { $0.id == lesson.id }) else {
            addExtraLesson(lesson)
            return
        }
        extraLessons[idx] = lesson
        extraLessons.sort { ($0.startTime, $0.title) < ($1.startTime, $1.title) }
        save()
    }

    func removeExtraLesson(id: String) {
        extraLessons.removeAll { $0.id == id }
        save()
    }

    // MARK: - Homework & Grade Actions

    func toggleDone(_ item: HomeworkItem) {
        if doneHomeworkIDs.contains(item.id) {
            doneHomeworkIDs.remove(item.id)
        } else {
            doneHomeworkIDs.insert(item.id)
        }
        save()
        rescheduleReminders()
    }

    func moveToTrash(_ item: HomeworkItem) {
        deletedHomeworkIDs.insert(item.id)
        save()
        rescheduleReminders()
    }

    func restoreFromTrash(_ item: HomeworkItem) {
        deletedHomeworkIDs.remove(item.id)
        save()
        rescheduleReminders()
    }

    func deleteForever(_ item: HomeworkItem) {
        if item.isManual {
            manualHomework.removeAll { $0.id == item.id }
            deletedHomeworkIDs.remove(item.id)
            doneHomeworkIDs.remove(item.id)
        } else {
            deletedHomeworkIDs.insert(item.id)
        }
        save()
    }

    func emptyTrash() {
        let manualIds = Set(manualHomework.map(\.id))
        manualHomework.removeAll { deletedHomeworkIDs.contains($0.id) }
        deletedHomeworkIDs.subtract(manualIds)
        save()
    }

    func addManualHomework(subject: String, text: String, dueDate: Date) {
        let hw = HomeworkItem(
            id: "manual_\(UUID().uuidString)",
            subject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
            text: text.trimmingCharacters(in: .whitespacesAndNewlines),
            dueDateISO: DateUtils.isoString(dueDate),
            assignedDateISO: DateUtils.isoString(Date()),
            isDone: false,
            isDeleted: false,
            isManual: true,
            lessonId: "",
            attachments: []
        )
        manualHomework.append(hw)
        save()
        rescheduleReminders()
    }

    func addManualGrade(subject: String, value: String, weight: Int, date: Date, comment: String) {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !rawValue.isEmpty else { return }
        let storedValue = sourceGradeScale.convertValue(rawValue, from: gradeScale)
        let entry = GradeEntry(
            id: "mgrade_\(UUID().uuidString)",
            value: storedValue,
            weight: max(1, weight),
            dateISO: DateUtils.isoString(date),
            workKind: "Вручную",
            comment: comment,
            periodId: "",
            periodName: "",
            isManual: true
        )
        manualGrades[trimmed, default: []].append(entry)
        save()
    }

    func removeManualGrade(subject: String, entryId: String) {
        manualGrades[subject]?.removeAll { $0.id == entryId }
        if manualGrades[subject]?.isEmpty == true {
            manualGrades.removeValue(forKey: subject)
        }
        save()
    }

    // MARK: - Auth & Sync

    func completeLogin(session newSession: EpguSession) async {
        self.session = newSession
        KeychainStore.saveSession(newSession)
        self.isDemoData = false
        self.showLoginSheet = false
        await syncNow()
    }

    func signOut() {
        KeychainStore.clearSession()
        session = nil
        profile = nil
        lessons = []
        homework = []
        grades = []
        lastSync = nil
        syncError = nil
        loadDemoData()
        save()
    }

    func syncNow(anchorDate: Date = Date()) async {
        guard let currentSession = session, currentSession.isValid else {
            return
        }
        // If a sync is already running, wait for it instead of silently aborting or double-running.
        if let existing = activeSyncTask {
            await existing.value
            return
        }

        // Run inside an unstructured Task so SwiftUI .refreshable/view cancellations cannot kill the request!
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            self.isSyncing = true
            self.syncError = nil
            defer {
                self.isSyncing = false
                self.activeSyncTask = nil
            }

            let client = EpguClient(session: currentSession) { [weak self] updated in
                KeychainStore.saveSession(updated)
                Task { @MainActor in
                    self?.session = updated
                }
            }

            do {
                let prof = try await client.fetchProfile()
                self.profile = prof

                let monday = DateUtils.mondayOfWeek(containing: anchorDate)
                let schedFrom = DateUtils.addingWeeks(-1, to: monday)
                let schedTo = DateUtils.addingDays(20, to: monday)

                var errors: [String] = []

                async let schedResult: Result<[LessonItem], Error> = {
                    do { return .success(try await client.fetchSchedule(profile: prof, from: schedFrom, to: schedTo)) }
                    catch { return .failure(error) }
                }()
                async let hwResult: Result<[HomeworkItem], Error> = {
                    do { return .success(try await client.fetchHomework(profile: prof, from: schedFrom, to: schedTo)) }
                    catch { return .failure(error) }
                }()
                async let marksResult: Result<[SubjectGrades], Error> = {
                    do { return .success(try await client.fetchMarks(profile: prof)) }
                    catch { return .failure(error) }
                }()

                let (sRes, hRes, mRes) = await (schedResult, hwResult, marksResult)

                if case .success(let fetchedLessons) = sRes {
                    self.lessons = fetchedLessons
                    self.syncBellsFromLessons(overwriteManual: false)
                } else if case .failure(let e) = sRes, !Self.isCancelledError(e) {
                    errors.append("Расписание: \(e.localizedDescription)")
                }

                if case .success(let fetchedHW) = hRes {
                    self.homework = fetchedHW
                } else if case .failure(let e) = hRes, !Self.isCancelledError(e) {
                    errors.append("ДЗ: \(e.localizedDescription)")
                }

                if case .success(let fetchedMarks) = mRes {
                    self.grades = fetchedMarks
                } else if case .failure(let e) = mRes, !Self.isCancelledError(e) {
                    errors.append("Оценки: \(e.localizedDescription)")
                }

                if errors.count < 3 {
                    self.isDemoData = false
                    self.lastSync = Date()
                    self.save()
                    self.rescheduleReminders()
                }
                if !errors.isEmpty {
                    let joined = errors.joined(separator: "\n")
                    self.syncError = joined
                    EpguLog.shared.appendNote("syncNow partial errors: \(joined)")
                }
            } catch {
                if !Self.isCancelledError(error) {
                    self.syncError = error.localizedDescription
                    EpguLog.shared.appendNote("syncNow failed: \(error.localizedDescription)")
                }
            }
        }

        activeSyncTask = task
        await task.value
    }

    private static func isCancelledError(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let urlError = error as? URLError, urlError.code == .cancelled { return true }
        let ns = error as NSError
        return ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled
    }

    func rescheduleReminders() {
        NotificationService.scheduleHomeworkReminder(
            enabled: hwReminderEnabled,
            hour: hwReminderHour,
            minute: hwReminderMinute,
            homework: activeHomework
        )
    }

    // MARK: - Persistence

    private func save() {
        let payload = PersistedState(
            profile: profile,
            lessons: lessons,
            homework: homework,
            grades: grades,
            doneHomeworkIDs: doneHomeworkIDs,
            deletedHomeworkIDs: deletedHomeworkIDs,
            manualHomework: manualHomework,
            manualGrades: manualGrades,
            bellsByWeekday: bellsByWeekday,
            customHolidays: customHolidays,
            extraLessons: extraLessons,
            lastSync: lastSync,
            gradeScaleRaw: gradeScale.rawValue,
            sourceGradeScaleRaw: sourceGradeScale.rawValue,
            schoolYearSystemRaw: schoolYearSystem.rawValue,
            strictRounding: strictRounding,
            accentRaw: accent.rawValue,
            appearanceRaw: appearance.rawValue,
            showGradeDroplets: showGradeDroplets,
            hwReminderEnabled: hwReminderEnabled,
            hwReminderHour: hwReminderHour,
            hwReminderMinute: hwReminderMinute,
            isDemoData: isDemoData
        )
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: saveURL, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: saveURL),
              let state = try? JSONDecoder().decode(PersistedState.self, from: data) else {
            return
        }
        profile = state.profile
        lessons = state.lessons
        homework = state.homework
        grades = state.grades
        doneHomeworkIDs = state.doneHomeworkIDs
        deletedHomeworkIDs = state.deletedHomeworkIDs
        manualHomework = state.manualHomework
        manualGrades = state.manualGrades
        bellsByWeekday = state.bellsByWeekday
        customHolidays = state.customHolidays
        extraLessons = state.extraLessons
        lastSync = state.lastSync
        gradeScale = GradeScale(rawValue: state.gradeScaleRaw) ?? .five
        sourceGradeScale = GradeScale(rawValue: state.sourceGradeScaleRaw) ?? .five
        schoolYearSystem = SchoolYearSystem(rawValue: state.schoolYearSystemRaw) ?? .quarters
        strictRounding = state.strictRounding
        accent = AppAccent(rawValue: state.accentRaw) ?? .ocean
        appearance = AppAppearance(rawValue: state.appearanceRaw) ?? .system
        showGradeDroplets = state.showGradeDroplets
        hwReminderEnabled = state.hwReminderEnabled
        hwReminderHour = state.hwReminderHour
        hwReminderMinute = state.hwReminderMinute
        isDemoData = state.isDemoData
    }

    // MARK: - Demo Preview Data (shown before connecting Госуслуги)

    func loadDemoData() {
        let today = DateUtils.startOfDay(Date())
        let monday = DateUtils.mondayOfWeek(containing: today)
        let tomorrow = DateUtils.addingDays(1, to: today)
        let dISO = DateUtils.isoString(today)
        let tISO = DateUtils.isoString(tomorrow)
        let mISO = DateUtils.isoString(monday)

        profile = .demo
        isDemoData = true

        lessons = [
            LessonItem(
                id: "demo_1", dateISO: dISO, startTime: "08:30", endTime: "09:15",
                subject: "Алгебра", room: "304", teacher: "Иванова Елена Петровна",
                isDistant: false, isCancelled: false, isReplaced: false,
                homeworkText: "§14, №312–315 (в, г). Подготовиться к мини-самостоятельной по логарифмам.",
                homeworkId: "demo_hw_1",
                attachments: [AttachmentItem(title: "Конспект_логарифмы.pdf", url: "https://example.com")],
                marks: [LessonMark(value: "5", weight: 2, comment: "Самостоятельная", workKind: "С/р")],
                number: 1
            ),
            LessonItem(
                id: "demo_2", dateISO: dISO, startTime: "09:25", endTime: "10:10",
                subject: "Русский язык", room: "212", teacher: "Соколова Мария Ивановна",
                isDistant: false, isCancelled: false, isReplaced: false,
                homeworkText: "Упр. 184, выписать 5 предложений с причастными оборотами и подчеркнуть основы.",
                homeworkId: "demo_hw_2",
                attachments: [],
                marks: [LessonMark(value: "4", weight: 1, comment: "", workKind: "Ответ")],
                number: 2
            ),
            LessonItem(
                id: "demo_3", dateISO: dISO, startTime: "10:25", endTime: "11:10",
                subject: "Физика", room: "408", teacher: "Петров Андрей Сергеевич",
                isDistant: false, isCancelled: false, isReplaced: false,
                homeworkText: "Решить задачи 452, 455 из сборника Рымкевича. Записать дано и перевод в СИ.",
                homeworkId: "demo_hw_3",
                attachments: [],
                marks: [],
                number: 3
            ),
            LessonItem(
                id: "demo_4", dateISO: dISO, startTime: "11:25", endTime: "12:10",
                subject: "Английский язык", room: "115", teacher: "Морозова Анна Олеговна",
                isDistant: false, isCancelled: false, isReplaced: false,
                homeworkText: "SB p. 42 ex. 3, 4; выучить слова из модуля 3B.",
                homeworkId: "demo_hw_4",
                attachments: [],
                marks: [LessonMark(value: "5", weight: 1, comment: "Диалог", workKind: "Устный")],
                number: 4
            ),
            LessonItem(
                id: "demo_5", dateISO: dISO, startTime: "12:25", endTime: "13:10",
                subject: "Информатика", room: "220", teacher: "Волков Дмитрий Алексеевич",
                isDistant: true, isCancelled: false, isReplaced: false,
                homeworkText: "Написать программу на Python для сортировки списка подсчётом и прикрепить файл.",
                homeworkId: "demo_hw_5",
                attachments: [AttachmentItem(title: "Условие задачи", url: "https://example.com")],
                marks: [],
                number: 5
            ),
            LessonItem(
                id: "demo_6", dateISO: tISO, startTime: "08:30", endTime: "09:15",
                subject: "Геометрия", room: "304", teacher: "Иванова Елена Петровна",
                isDistant: false, isCancelled: false, isReplaced: false,
                homeworkText: "Доказать теорему о трёх перпендикулярах, №143.",
                homeworkId: "demo_hw_6",
                attachments: [],
                marks: [],
                number: 1
            ),
            LessonItem(
                id: "demo_7", dateISO: tISO, startTime: "09:25", endTime: "10:10",
                subject: "История", room: "310", teacher: "Новиков Сергей Павлович",
                isDistant: false, isCancelled: false, isReplaced: false,
                homeworkText: "§21, ответить письменно на вопросы 2 и 4 после параграфа.",
                homeworkId: "demo_hw_7",
                attachments: [],
                marks: [],
                number: 2
            ),
            LessonItem(
                id: "demo_8", dateISO: tISO, startTime: "10:25", endTime: "11:10",
                subject: "Литература", room: "212", teacher: "Соколова Мария Ивановна",
                isDistant: false, isCancelled: false, isReplaced: false,
                homeworkText: "Дочитать 2 главу «Обломова», выписать цитаты для характеристики героя.",
                homeworkId: "demo_hw_8",
                attachments: [],
                marks: [],
                number: 3
            ),
        ]

        let dPlus2 = DateUtils.isoString(DateUtils.addingDays(2, to: today))
        let dPlus3 = DateUtils.isoString(DateUtils.addingDays(3, to: today))
        let dPlus4 = DateUtils.isoString(DateUtils.addingDays(4, to: today))
        let dPlus11 = DateUtils.isoString(DateUtils.addingDays(11, to: today))

        homework = [
            HomeworkItem(id: "demo_hw_1", subject: "Алгебра", text: "§14, №312–315 (в, г). Подготовиться к мини-самостоятельной по логарифмам.", dueDateISO: dPlus4, assignedDateISO: mISO, isDone: false, isDeleted: false, isManual: false, lessonId: "demo_1", attachments: [AttachmentItem(title: "Конспект_логарифмы.pdf", url: "https://example.com")]),
            HomeworkItem(id: "demo_hw_1b", subject: "Алгебра", text: "Подготовить проект по показательным уравнениям и защитить решение у доски.", dueDateISO: dPlus11, assignedDateISO: mISO, isDone: false, isDeleted: false, isManual: false, lessonId: "", attachments: []),
            HomeworkItem(id: "demo_hw_2", subject: "Русский язык", text: "Упр. 184, выписать 5 предложений с причастными оборотами и подчеркнуть основы.", dueDateISO: dISO, assignedDateISO: mISO, isDone: true, isDeleted: false, isManual: false, lessonId: "demo_2", attachments: []),
            HomeworkItem(id: "demo_hw_3", subject: "Физика", text: "Решить задачи 452, 455 из сборника Рымкевича. Записать дано и перевод в СИ.", dueDateISO: dPlus2, assignedDateISO: mISO, isDone: false, isDeleted: false, isManual: false, lessonId: "demo_3", attachments: []),
            HomeworkItem(id: "demo_hw_4", subject: "Английский язык", text: "SB p. 42 ex. 3, 4; выучить слова из модуля 3B.", dueDateISO: dPlus3, assignedDateISO: mISO, isDone: false, isDeleted: false, isManual: false, lessonId: "demo_4", attachments: []),
            HomeworkItem(id: "demo_hw_5", subject: "Информатика", text: "Написать программу на Python для сортировки списка подсчётом и прикрепить файл.", dueDateISO: dPlus2, assignedDateISO: mISO, isDone: false, isDeleted: false, isManual: false, lessonId: "demo_5", attachments: []),
            HomeworkItem(id: "demo_hw_6", subject: "Геометрия", text: "Доказать теорему о трёх перпендикулярах, №143.", dueDateISO: dPlus2, assignedDateISO: dISO, isDone: false, isDeleted: false, isManual: false, lessonId: "demo_6", attachments: []),
            HomeworkItem(id: "demo_hw_7", subject: "История", text: "§21, ответить письменно на вопросы 2 и 4 после параграфа.", dueDateISO: dPlus2, assignedDateISO: dISO, isDone: false, isDeleted: false, isManual: false, lessonId: "demo_7", attachments: []),
            HomeworkItem(id: "demo_hw_8", subject: "Литература", text: "Дочитать 2 главу «Обломова», выписать цитаты для характеристики героя.", dueDateISO: dPlus2, assignedDateISO: dISO, isDone: false, isDeleted: false, isManual: false, lessonId: "demo_8", attachments: []),
        ]
        doneHomeworkIDs = ["demo_hw_2"]

        func dAgo(_ n: Int) -> String { DateUtils.isoString(DateUtils.addingDays(-n, to: today)) }
        grades = [
            SubjectGrades(name: "Алгебра", marks: [
                GradeEntry(id: "g1", value: "4", weight: 1, dateISO: dAgo(34), workKind: "Устный ответ", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g2", value: "5", weight: 2, dateISO: dAgo(26), workKind: "Контрольная работа", comment: "Отлично!", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g3", value: "4", weight: 1, dateISO: dAgo(18), workKind: "Работа на уроке", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g4", value: "5", weight: 2, dateISO: dAgo(9), workKind: "Самостоятельная", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g5", value: "3/2", weight: 1, dateISO: dAgo(4), workKind: "Проверка ДЗ", comment: "Нужно доделать", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g6", value: "5", weight: 2, dateISO: dAgo(0), workKind: "Самостоятельная", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
            ], periodMark: "4", yearMark: "5", serverAverage: "", finalMarks: [
                FinalMarkEntry(value: "4", kind: .quarter, number: 1, title: "1 четверть"),
                FinalMarkEntry(value: "5", kind: .quarter, number: 2, title: "2 четверть"),
                FinalMarkEntry(value: "5", kind: .half, number: 1, title: "1 полугодие"),
                FinalMarkEntry(value: "5", kind: .oge, title: "Экзамен ОГЭ", comment: "Демо-пример экзаменационной оценки"),
                FinalMarkEntry(value: "5", kind: .year, title: "Годовая оценка"),
            ]),
            SubjectGrades(name: "Русский язык", marks: [
                GradeEntry(id: "g10", value: "4", weight: 1, dateISO: dAgo(30), workKind: "Диктант", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g11", value: "5", weight: 2, dateISO: dAgo(21), workKind: "Сочинение", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g12", value: "4", weight: 1, dateISO: dAgo(11), workKind: "Тест", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g13", value: "4", weight: 1, dateISO: dAgo(0), workKind: "Ответ", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
            ], periodMark: "4", yearMark: "4", serverAverage: "", finalMarks: [
                FinalMarkEntry(value: "4", kind: .quarter, number: 1, title: "1 четверть"),
                FinalMarkEntry(value: "4", kind: .quarter, number: 2, title: "2 четверть"),
                FinalMarkEntry(value: "4", kind: .half, number: 1, title: "1 полугодие"),
                FinalMarkEntry(value: "4", kind: .year, title: "Годовая оценка"),
            ]),
            SubjectGrades(name: "Физика", marks: [
                GradeEntry(id: "g20", value: "5", weight: 2, dateISO: dAgo(28), workKind: "Лабораторная", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g21", value: "5", weight: 1, dateISO: dAgo(15), workKind: "Ответ", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g22", value: "4", weight: 2, dateISO: dAgo(6), workKind: "Контрольная", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
            ], periodMark: "5", yearMark: "", serverAverage: "", finalMarks: [
                FinalMarkEntry(value: "5", kind: .quarter, number: 1, title: "1 четверть"),
                FinalMarkEntry(value: "5", kind: .quarter, number: 2, title: "2 четверть"),
                FinalMarkEntry(value: "5", kind: .extra, periodId: "vpr", title: "ВПР по физике"),
            ]),
            SubjectGrades(name: "Английский язык", marks: [
                GradeEntry(id: "g30", value: "5", weight: 1, dateISO: dAgo(24), workKind: "Словарь", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g31", value: "5", weight: 2, dateISO: dAgo(12), workKind: "Unit Test", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g32", value: "5", weight: 1, dateISO: dAgo(0), workKind: "Диалог", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
            ], periodMark: "5", yearMark: "", serverAverage: "", finalMarks: [
                FinalMarkEntry(value: "5", kind: .quarter, number: 1, title: "1 четверть"),
                FinalMarkEntry(value: "5", kind: .quarter, number: 2, title: "2 четверть"),
                FinalMarkEntry(value: "5", kind: .half, number: 1, title: "1 полугодие"),
            ]),
            SubjectGrades(name: "Информатика", marks: [
                GradeEntry(id: "g40", value: "5", weight: 2, dateISO: dAgo(20), workKind: "Практическая", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
                GradeEntry(id: "g41", value: "5", weight: 1, dateISO: dAgo(7), workKind: "Задача", comment: "", periodId: "p2", periodName: "2 четверть", isManual: false),
            ], periodMark: "5", yearMark: "", serverAverage: "", finalMarks: [
                FinalMarkEntry(value: "5", kind: .quarter, number: 1, title: "1 четверть"),
                FinalMarkEntry(value: "5", kind: .quarter, number: 2, title: "2 четверть"),
            ]),
        ]
    }
}
