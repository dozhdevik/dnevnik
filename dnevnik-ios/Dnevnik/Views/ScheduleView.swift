import Combine
import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var selectedDate: Date = DateUtils.startOfDay(Date())
    @State private var selectedLesson: LessonItem?
    @State private var showAddHW = false
    @State private var showAddExtra = false
    @State private var editingExtra: ExtraLesson?
    @State private var now: Date = Date()

    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var weekMonday: Date {
        DateUtils.mondayOfWeek(containing: selectedDate)
    }

    private var weekDays: [Date] {
        let sunday = DateUtils.addingDays(6, to: weekMonday)
        let showSunday = DateUtils.isoWeekday(selectedDate) == 7 || !store.lessons(for: sunday).isEmpty
        let count = showSunday ? 7 : 6
        return (0..<count).map { DateUtils.addingDays($0, to: weekMonday) }
    }

    private var dayLessons: [LessonItem] {
        store.lessons(for: selectedDate)
    }

    private var todayFocus: DiaryStore.LessonFocus? {
        store.lessonFocus(for: selectedDate, now: now)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                ScrollView {
                    LazyVStack(spacing: 14) {
                        if !store.isSignedIn {
                            connectBanner
                        }

                        if let err = store.syncError {
                            errorBanner(err)
                        }

                        weekStrip

                        if let holiday = store.holiday(on: selectedDate) {
                            holidayCard(holiday)
                        }

                        if dayLessons.isEmpty {
                            emptyDayCard
                        } else {
                            AdaptiveGlassContainer(spacing: 14) {
                                VStack(spacing: 12) {
                                    ForEach(dayLessons) { lesson in
                                        let isFocused = todayFocus?.lessonId == lesson.id
                                        LessonGlassCard(
                                            lesson: lesson,
                                            linkedHomework: store.homework(for: lesson),
                                            bells: store.bellSlots(for: DateUtils.isoWeekday(selectedDate)),
                                            focus: isFocused ? todayFocus : nil,
                                            onEditExtra: { extra in
                                                editingExtra = extra
                                            }
                                        )
                                        .onTapGesture {
                                            selectedLesson = lesson
                                        }
                                    }
                                }
                            }
                        }

                        Color.clear.frame(height: 24)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .refreshable {
                    await store.syncNow(anchorDate: selectedDate)
                }
            }
            .navigationTitle(DateUtils.dayTitle(selectedDate))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            selectedDate = DateUtils.startOfDay(Date())
                        }
                    } label: {
                        Text("Сегодня")
                            .font(.subheadline.weight(.semibold))
                    }
                    .opacity(DateUtils.isSameDay(selectedDate, Date()) ? 0.45 : 1)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showAddExtra = true
                        } label: {
                            Label("Внешкольный урок", systemImage: "sparkles")
                        }
                        Button {
                            showAddHW = true
                        } label: {
                            Label("Домашнее задание", systemImage: "text.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    Button {
                        Task { await store.syncNow(anchorDate: selectedDate) }
                    } label: {
                        if store.isSyncing {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(!store.isSignedIn || store.isSyncing)
                }
            }
            .onReceive(clock) { tick in
                now = tick
            }
            .sheet(item: $selectedLesson) { lesson in
                LessonDetailSheet(lesson: lesson, date: selectedDate)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showAddHW) {
                AddHomeworkSheet(defaultDate: selectedDate)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showAddExtra) {
                AddEditExtraLessonSheet(defaultDate: selectedDate)
                    .environmentObject(store)
            }
            .sheet(item: $editingExtra) { extra in
                AddEditExtraLessonSheet(editing: extra)
                    .environmentObject(store)
            }
        }
    }

    private var connectBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "building.columns.fill")
                .font(.title3)
                .foregroundStyle(store.accent.color)
                .frame(width: 40, height: 40)
                .liquidGlass(in: Circle(), tint: store.accent.color.opacity(0.25))

            VStack(alignment: .leading, spacing: 2) {
                Text("Демо-режим")
                    .font(.subheadline.weight(.semibold))
                Text("Подключи «Мою школу» через Госуслуги")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Войти") {
                store.showLoginSheet = true
            }
            .font(.subheadline.weight(.semibold))
            .glassButtonStyle(prominent: true)
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 22, tint: store.accent.color.opacity(0.12))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(3)
            Spacer()
            Button {
                store.syncError = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .liquidGlassCard(cornerRadius: 18, tint: .orange.opacity(0.18))
    }

    private var weekStrip: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selectedDate = DateUtils.addingWeeks(-1, to: selectedDate)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 32, height: 32)
                }
                .liquidGlass(in: Circle(), interactive: true)

                Spacer()
                Text(DateUtils.ruMonthYearFormatter.string(from: selectedDate).capitalized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selectedDate = DateUtils.addingWeeks(1, to: selectedDate)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 32, height: 32)
                }
                .liquidGlass(in: Circle(), interactive: true)
            }

            AdaptiveGlassContainer(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(weekDays, id: \.self) { day in
                        let isSelected = DateUtils.isSameDay(day, selectedDate)
                        let isToday = DateUtils.isSameDay(day, Date())
                        let hasLessons = !store.lessons(for: day).isEmpty
                        let dayNum = DateUtils.calendarRU.component(.day, from: day)

                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                selectedDate = day
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Text(DateUtils.weekdayShort(day))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(isSelected ? .white : .secondary)
                                Text("\(dayNum)")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(isSelected ? .white : (isToday ? store.accent.color : .primary))
                                Circle()
                                    .fill(isSelected ? .white.opacity(0.9) : (hasLessons ? store.accent.color : .clear))
                                    .frame(width: 4, height: 4)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .liquidGlass(
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous),
                                tint: isSelected ? store.accent.color : (isToday ? store.accent.color.opacity(0.16) : nil),
                                interactive: true
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func holidayCard(_ holiday: HolidaySpan) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.max.fill")
                .font(.title3)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(holiday.name)
                    .font(.subheadline.weight(.semibold))
                Text(holiday.rangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 20, tint: .orange.opacity(0.18))
    }

    private var emptyDayCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 36))
                .foregroundStyle(store.accent.color.opacity(0.8))
            Text("Уроков нет")
                .font(.headline)
            Text(store.isSignedIn ? "На этот день расписание пустое. Потяни вниз, чтобы обновить." : "Подключи «Мою школу», чтобы увидеть своё расписание.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                showAddExtra = true
            } label: {
                Label("Добавить внешкольный урок", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .glassButtonStyle()
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(32)
        .liquidGlassCard(cornerRadius: 26)
    }
}

private struct LessonGlassCard: View {
    @EnvironmentObject private var store: DiaryStore
    let lesson: LessonItem
    let linkedHomework: [HomeworkItem]
    let bells: [BellSlot]
    let focus: DiaryStore.LessonFocus?
    var onEditExtra: ((ExtraLesson) -> Void)? = nil

    private var isHighlighted: Bool { focus != nil }
    private var isCurrent: Bool { focus?.kind == .current }
    private var extraColor: Color { store.accent == .indigo ? .teal : .indigo }

    private var displayTime: (String, String) {
        if !lesson.startTime.isEmpty {
            return (lesson.startTime, lesson.endTime)
        }
        if let slot = bells.first(where: { $0.number == lesson.number }) {
            return (DateUtils.minutesToHHMM(slot.startMinutes), DateUtils.minutesToHHMM(slot.endMinutes))
        }
        return ("—", "")
    }

    private var effectiveHWText: String {
        let fromLinked = linkedHomework.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n")
        return fromLinked.isEmpty ? lesson.homeworkText : fromLinked
    }

    private var effectiveAttachments: [AttachmentItem] {
        var list = lesson.attachments
        for hw in linkedHomework {
            for att in hw.attachments where !list.contains(att) {
                list.append(att)
            }
        }
        return list
    }

    private var primaryHW: HomeworkItem? { linkedHomework.first }
    private var isHWDone: Bool { primaryHW?.isDone ?? false }
    private var hasHW: Bool { !effectiveHWText.isEmpty || !effectiveAttachments.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: isHighlighted ? 12 : 10) {
            if let focus {
                HStack(spacing: 6) {
                    Circle()
                        .fill(focus.kind == .current ? store.accent.color : .orange)
                        .frame(width: 7, height: 7)
                    Text(focus.kind == .current ? "СЕЙЧАС · ЕЩЁ \(focus.minutesLeft) МИН" : "ДАЛЕЕ · ЧЕРЕЗ \(focus.minutesLeft) МИН")
                        .font(.caption2.weight(.heavy))
                        .tracking(1.1)
                        .foregroundStyle(focus.kind == .current ? store.accent.color : .orange)
                    Spacer()
                    Text("\(displayTime.0)–\(displayTime.1)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            HStack(alignment: .top, spacing: 12) {
                // Number & Bell time
                VStack(spacing: 2) {
                    if lesson.isExtra {
                        Image(systemName: "sparkles")
                            .font((isHighlighted ? Font.body : Font.caption).weight(.bold))
                            .foregroundStyle(isCurrent ? store.accent.color : (isHighlighted ? .orange : extraColor))
                            .frame(width: isHighlighted ? 36 : 28, height: isHighlighted ? 36 : 28)
                            .liquidGlass(
                                in: Circle(),
                                tint: (isHighlighted ? (isCurrent ? store.accent.color : .orange) : extraColor).opacity(isHighlighted ? 0.28 : 0.20)
                            )
                    } else {
                        Text("\(lesson.number)")
                            .font((isHighlighted ? Font.title3 : Font.subheadline).weight(.bold))
                            .foregroundStyle(lesson.isCancelled ? .secondary : (isCurrent ? store.accent.color : (isHighlighted ? .orange : store.accent.color)))
                            .frame(width: isHighlighted ? 36 : 28, height: isHighlighted ? 36 : 28)
                            .liquidGlass(
                                in: Circle(),
                                tint: (lesson.isCancelled ? Color.gray : (isHighlighted ? (isCurrent ? store.accent.color : .orange) : store.accent.color)).opacity(isHighlighted ? 0.28 : 0.18)
                            )
                    }
                    if !isHighlighted {
                        Text(displayTime.0)
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                        if !displayTime.1.isEmpty {
                            Text(displayTime.1)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(width: 44)

                // Subject details
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(lesson.subject)
                            .font((isHighlighted ? Font.title2 : Font.headline).weight(isHighlighted ? .bold : .semibold))
                            .strikethrough(lesson.isCancelled)
                            .foregroundStyle(lesson.isCancelled ? .secondary : .primary)
                            .lineLimit(2)

                        if lesson.isExtra {
                            Text("Внешкол.")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(extraColor.opacity(0.2), in: Capsule())
                                .foregroundStyle(extraColor)
                        }
                        if lesson.isReplaced {
                            Text("Замена")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.2), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                        if lesson.isCancelled {
                            Text("Отменён")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.red.opacity(0.2), in: Capsule())
                                .foregroundStyle(.red)
                        }
                    }

                    HStack(spacing: 10) {
                        if !lesson.room.isEmpty {
                            Label(lesson.room, systemImage: lesson.isDistant ? "video" : "mappin.and.ellipse")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if !lesson.teacher.isEmpty {
                            Text(lesson.teacher)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }

                    // Clean homework text line (no inline droplet pill in schedule)
                    if hasHW {
                        HStack(spacing: 6) {
                            Image(systemName: isHWDone ? "checkmark.circle.fill" : "text.alignleft")
                                .font(.caption2)
                                .foregroundStyle(isHWDone ? Color.green : .secondary)
                            Text(effectiveHWText.isEmpty ? "Есть вложение" : effectiveHWText)
                                .font(.caption)
                                .lineLimit(1)
                                .strikethrough(isHWDone)
                                .foregroundStyle(isHWDone ? .tertiary : .secondary)
                            if !effectiveAttachments.isEmpty {
                                Image(systemName: "paperclip")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.top, 2)
                    }

                    // Grade droplets (HOLD to preview details)
                    if store.showGradeDroplets && !lesson.marks.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(lesson.marks) { mark in
                                    let shownValue = store.displayGrade(mark.value)
                                    let originalValue = store.originalGradeIfConverted(mark.value)
                                    GradeDroplet(value: shownValue, weight: mark.weight, scale: store.gradeScale)
                                        .contextMenu {
                                            Button {
                                                UIPasteboard.general.string = "\(lesson.subject): \(shownValue)"
                                            } label: {
                                                Label("Скопировать", systemImage: "doc.on.doc")
                                            }
                                        } preview: {
                                            GradePreviewCard(
                                                subject: lesson.subject,
                                                value: shownValue,
                                                weight: mark.weight,
                                                dateText: DateUtils.dayTitle(lesson.date ?? Date()),
                                                workKind: mark.workKind,
                                                comment: mark.comment,
                                                scale: store.gradeScale,
                                                originalValue: originalValue
                                            )
                                        }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .padding(.top, 4)
                    }
                }
                Spacer(minLength: 0)
            }

            if let focus, focus.kind == .current {
                ProgressView(value: min(1, max(0, focus.progress)))
                    .tint(store.accent.color)
            }
        }
        .padding(.horizontal, isHighlighted ? 16 : 14)
        .padding(.vertical, isHighlighted ? 20 : 14)
        .liquidGlassCard(
            cornerRadius: isHighlighted ? 26 : 24,
            tint: focus.map { $0.kind == .current ? store.accent.color.opacity(0.22) : Color.orange.opacity(0.16) }
        )
        // Also allow long-pressing the entire lesson card to peek at homework!
        .contextMenu {
            if lesson.isExtra, let extra = store.extraLesson(withId: lesson.extraLessonId) {
                Button {
                    onEditExtra?(extra)
                } label: {
                    Label("Изменить", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    store.removeExtraLesson(id: extra.id)
                } label: {
                    Label("Удалить", systemImage: "trash")
                }
            }
            if hasHW {
                if let hw = primaryHW {
                    Button {
                        store.toggleDone(hw)
                    } label: {
                        Label(hw.isDone ? "Снять отметку" : "Отметить готовым", systemImage: hw.isDone ? "arrow.uturn.backward" : "checkmark.circle")
                    }
                }
                Button {
                    UIPasteboard.general.string = effectiveHWText
                } label: {
                    Label(lesson.isExtra ? "Скопировать заметку" : "Скопировать ДЗ", systemImage: "doc.on.doc")
                }
            }
            Button {
                UIPasteboard.general.string = lesson.subject
            } label: {
                Label("Скопировать предмет", systemImage: "textformat")
            }
        } preview: {
            HomeworkPreviewCard(
                subject: lesson.subject,
                dueLabel: "\(displayTime.0)\(displayTime.1.isEmpty ? "" : "–\(displayTime.1)")",
                text: effectiveHWText,
                teacher: lesson.teacher,
                room: lesson.room,
                isDone: isHWDone,
                attachments: effectiveAttachments,
                accent: store.accent.color
            )
        }
    }
}

private struct LessonDetailSheet: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss
    let lesson: LessonItem
    let date: Date

    @State private var editingExtra: ExtraLesson?
    @State private var showDeleteConfirm = false

    private var currentLesson: LessonItem {
        if lesson.isExtra, let extra = store.extraLesson(withId: lesson.extraLessonId) {
            return extra.toLessonItem(for: date)
        }
        return lesson
    }

    private var linkedHW: [HomeworkItem] { store.homework(for: currentLesson) }
    private var extraModel: ExtraLesson? {
        currentLesson.isExtra ? store.extraLesson(withId: currentLesson.extraLessonId) : nil
    }
    private var extraColor: Color { store.accent == .indigo ? .teal : .indigo }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .center, spacing: 8) {
                                Text(currentLesson.subject)
                                    .font(.title2.weight(.bold))
                                if currentLesson.isExtra {
                                    Text("Внешкол.")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(extraColor.opacity(0.2), in: Capsule())
                                        .foregroundStyle(extraColor)
                                }
                            }
                            HStack(spacing: 12) {
                                Label(DateUtils.dayTitle(date), systemImage: "calendar")
                                if !currentLesson.startTime.isEmpty {
                                    Label("\(currentLesson.startTime)–\(currentLesson.endTime)", systemImage: "clock")
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            if let extra = extraModel, extra.isRecurring {
                                Label(extra.scheduleSummary, systemImage: "repeat")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            if !currentLesson.room.isEmpty {
                                Label(
                                    currentLesson.isExtra ? currentLesson.room : "Кабинет: \(currentLesson.room)",
                                    systemImage: currentLesson.isDistant ? "video" : "mappin.and.ellipse"
                                )
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            if !currentLesson.teacher.isEmpty {
                                Label(currentLesson.teacher, systemImage: "person")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 24)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label(
                                    currentLesson.isExtra ? "Заметка" : "Домашнее задание",
                                    systemImage: currentLesson.isExtra ? "note.text" : "drop.fill"
                                )
                                    .font(.headline)
                                    .foregroundStyle(currentLesson.isExtra ? extraColor : store.accent.color)
                                Spacer()
                                if let hw = linkedHW.first {
                                    Button(hw.isDone ? "Сделано" : "Отметить") {
                                        store.toggleDone(hw)
                                    }
                                    .font(.subheadline.weight(.semibold))
                                    .glassButtonStyle(prominent: !hw.isDone)
                                }
                            }
                            let text = linkedHW.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n")
                            let display = text.isEmpty ? currentLesson.homeworkText : text
                            Text(display.isEmpty ? (currentLesson.isExtra ? "Заметок нет." : "На этот урок ничего не задано.") : display)
                                .font(.body)
                                .textSelection(.enabled)
                                .foregroundStyle(display.isEmpty ? .secondary : .primary)

                            let allAtts = currentLesson.attachments + linkedHW.flatMap(\.attachments)
                            if !allAtts.isEmpty {
                                Divider()
                                ForEach(allAtts) { att in
                                    if let url = URL(string: att.url) {
                                        Link(destination: url) {
                                            HStack {
                                                Image(systemName: "paperclip")
                                                Text(att.title)
                                                    .lineLimit(1)
                                                Spacer()
                                                Image(systemName: "arrow.up.right")
                                                    .font(.caption)
                                            }
                                            .font(.subheadline.weight(.medium))
                                            .padding(.vertical, 6)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 24)

                        if !currentLesson.marks.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Оценки за урок", systemImage: "star.fill")
                                    .font(.headline)
                                HStack(spacing: 10) {
                                    ForEach(currentLesson.marks) { mark in
                                        HStack(spacing: 8) {
                                            GradeDroplet(value: store.displayGrade(mark.value), weight: mark.weight, scale: store.gradeScale, size: 40)
                                            if !mark.workKind.isEmpty || !mark.comment.isEmpty {
                                                VStack(alignment: .leading) {
                                                    if !mark.workKind.isEmpty {
                                                        Text(mark.workKind).font(.subheadline.weight(.medium))
                                                    }
                                                    if !mark.comment.isEmpty {
                                                        Text(mark.comment).font(.caption).foregroundStyle(.secondary)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(18)
                            .liquidGlassCard(cornerRadius: 24)
                        }

                        if let extra = extraModel {
                            HStack(spacing: 12) {
                                Button {
                                    editingExtra = extra
                                } label: {
                                    Label("Изменить", systemImage: "pencil")
                                        .frame(maxWidth: .infinity)
                                }
                                .glassButtonStyle()

                                Button(role: .destructive) {
                                    showDeleteConfirm = true
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                        .frame(maxWidth: .infinity)
                                }
                                .glassButtonStyle()
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(currentLesson.isExtra ? "Внешкольный урок" : "Урок \(currentLesson.number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
            .sheet(item: $editingExtra) { extra in
                AddEditExtraLessonSheet(editing: extra) {
                    dismiss()
                }
                .environmentObject(store)
            }
            .confirmationDialog("Удалить внешкольный урок?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let extra = extraModel {
                        store.removeExtraLesson(id: extra.id)
                    }
                    dismiss()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                if extraModel?.isRecurring == true {
                    Text("Занятие будет удалено из всех дней недели.")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
