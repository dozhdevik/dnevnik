import Combine
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var selectedLesson: LessonItem?
    @State private var selectedLessonDate: Date = DateUtils.startOfDay(Date())
    @State private var editingExtra: ExtraLesson?
    @State private var now: Date = Date()

    private let clock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    private var info: (date: Date, isTomorrow: Bool, lessonsEnded: Bool) {
        store.homeDisplayInfo(now: now)
    }

    private var displayLessons: [LessonItem] {
        store.lessons(for: info.date)
    }

    private var focus: DiaryStore.LessonFocus? {
        store.lessonFocus(for: info.date, now: now)
    }

    private var activeDroplets: [HomeworkItem] {
        store.activeHomework.filter { !$0.isDone }
    }

    private var statusBadge: (text: String, icon: String, color: Color) {
        if let f = focus {
            if f.kind == .current {
                return ("Идёт урок · осталось \(f.minutesLeft) мин", "dot.radiowaves.left.and.right", store.accent.color)
            } else {
                return ("Перемена · через \(f.minutesLeft) мин", "clock.fill", .orange)
            }
        }
        if info.isTomorrow {
            return (info.lessonsEnded ? "Уроки окончены · завтра" : "Завтра", "moon.stars.fill", store.accent.color)
        }
        if info.lessonsEnded {
            return ("Уроки окончены", "checkmark.circle.fill", .green)
        }
        return ("Сегодня", "sun.max.fill", store.accent.color)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if !store.isSignedIn {
                            connectBanner
                        }

                        if let err = store.syncError {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                Text(err)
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

                        // Live status pill
                        HStack(spacing: 8) {
                            Image(systemName: statusBadge.icon)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(statusBadge.color)
                            Text(statusBadge.text)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(DateUtils.weekdayShort(info.date) + ", " + DateUtils.ruShortDateFormatter.string(from: info.date))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .liquidGlass(in: Capsule(), tint: statusBadge.color.opacity(0.14))

                        // Schedule block (Today or Tomorrow 30m after last lesson)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(info.isTomorrow ? "РАСПИСАНИЕ · ЗАВТРА" : "РАСПИСАНИЕ · СЕГОДНЯ")
                                .font(.caption.weight(.bold))
                                .tracking(1.6)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)

                            if displayLessons.isEmpty {
                                VStack(spacing: 8) {
                                    Image(systemName: "sparkles")
                                        .font(.title2)
                                        .foregroundStyle(store.accent.color)
                                    Text(info.isTomorrow ? "На завтра уроков нет" : "Сегодня уроков нет")
                                        .font(.headline)
                                    if let h = store.holiday(on: info.date) {
                                        Text(h.name)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(24)
                                .liquidGlassCard(cornerRadius: 24)
                            } else {
                                AdaptiveGlassContainer(spacing: 12) {
                                    VStack(spacing: 10) {
                                        ForEach(displayLessons) { lesson in
                                            let isFocused = focus?.lessonId == lesson.id
                                            HomeLessonRow(
                                                lesson: lesson,
                                                date: info.date,
                                                focus: isFocused ? focus : nil,
                                                linkedHW: store.homework(for: lesson),
                                                bells: store.bellSlots(for: DateUtils.isoWeekday(info.date)),
                                                onEditExtra: { extra in
                                                    editingExtra = extra
                                                }
                                            )
                                            .onTapGesture {
                                                selectedLessonDate = info.date
                                                selectedLesson = lesson
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Signature Liquid Glass metaball homework droplets (size scales with deadline!)
                        if !activeDroplets.isEmpty {
                            HomeworkDropletCluster(
                                items: Array(activeDroplets.prefix(12)),
                                accent: store.accent.color,
                                onToggleDone: { store.toggleDone($0) },
                                onTrash: { store.moveToTrash($0) }
                            )
                            .padding(.top, 4)
                        }

                        Color.clear.frame(height: 24)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .refreshable {
                    await store.syncNow()
                    now = Date()
                }
            }
            .navigationTitle("Главная")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            await store.syncNow()
                            now = Date()
                        }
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
                HomeLessonDetailSheet(lesson: lesson, date: selectedLessonDate)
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
                Text("Войди в «Мою школу» через Госуслуги")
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
}

private struct HomeLessonRow: View {
    @EnvironmentObject private var store: DiaryStore
    let lesson: LessonItem
    let date: Date
    let focus: DiaryStore.LessonFocus?
    let linkedHW: [HomeworkItem]
    let bells: [BellSlot]
    var onEditExtra: ((ExtraLesson) -> Void)? = nil

    private var isHighlighted: Bool { focus != nil }
    private var isCurrent: Bool { focus?.kind == .current }
    private var extraColor: Color { store.accent == .indigo ? .teal : .indigo }

    private var displayTime: (String, String) {
        if !lesson.startTime.isEmpty { return (lesson.startTime, lesson.endTime) }
        if let slot = bells.first(where: { $0.number == lesson.number }) {
            return (DateUtils.minutesToHHMM(slot.startMinutes), DateUtils.minutesToHHMM(slot.endMinutes))
        }
        return ("—", "")
    }

    private var effectiveHW: String {
        let joined = linkedHW.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n")
        return joined.isEmpty ? lesson.homeworkText : joined
    }

    private var accentTint: Color? {
        guard let focus else { return nil }
        return focus.kind == .current ? store.accent.color.opacity(0.24) : Color.orange.opacity(0.18)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isHighlighted ? 10 : 4) {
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

            HStack(alignment: .center, spacing: 12) {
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
                        .foregroundStyle(lesson.isCancelled ? .secondary : (isCurrent ? store.accent.color : .primary))
                        .frame(width: isHighlighted ? 36 : 28, height: isHighlighted ? 36 : 28)
                        .liquidGlass(
                            in: Circle(),
                            tint: (isHighlighted ? (isCurrent ? store.accent.color : .orange) : store.accent.color).opacity(isHighlighted ? 0.28 : 0.14)
                        )
                }

                VStack(alignment: .leading, spacing: 3) {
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
                    }

                    HStack(spacing: 10) {
                        if !isHighlighted {
                            Text(displayTime.0)
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        if !lesson.room.isEmpty {
                            Label(lesson.room, systemImage: lesson.isDistant ? "video" : "mappin.and.ellipse")
                                .font(isHighlighted ? .subheadline : .caption)
                                .foregroundStyle(.secondary)
                        }
                        if isHighlighted && !lesson.teacher.isEmpty {
                            Text(lesson.teacher)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }

                    if !effectiveHW.isEmpty {
                        HStack(spacing: 5) {
                            Image(systemName: linkedHW.first?.isDone == true ? "checkmark.circle.fill" : "text.alignleft")
                                .font(.caption2)
                                .foregroundStyle(linkedHW.first?.isDone == true ? .green : .secondary)
                            Text(effectiveHW)
                                .font(isHighlighted ? .subheadline : .caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(isHighlighted ? 2 : 1)
                        }
                        .padding(.top, isHighlighted ? 2 : 0)
                    }
                }

                Spacer(minLength: 0)
            }

            if let focus, focus.kind == .current {
                ProgressView(value: min(1, max(0, focus.progress)))
                    .tint(store.accent.color)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, isHighlighted ? 18 : 14)
        .padding(.vertical, isHighlighted ? 20 : 12)
        .liquidGlassCard(cornerRadius: isHighlighted ? 26 : 20, tint: accentTint)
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
            if !effectiveHW.isEmpty {
                Button {
                    UIPasteboard.general.string = "\(lesson.subject): \(effectiveHW)"
                } label: {
                    Label(lesson.isExtra ? "Скопировать заметку" : "Скопировать ДЗ", systemImage: "doc.on.doc")
                }
            }
        } preview: {
            HomeworkPreviewCard(
                subject: lesson.subject,
                dueLabel: "\(displayTime.0)\(displayTime.1.isEmpty ? "" : "–\(displayTime.1)")",
                text: effectiveHW,
                teacher: lesson.teacher,
                room: lesson.room,
                isDone: linkedHW.first?.isDone ?? false,
                attachments: lesson.attachments + linkedHW.flatMap(\.attachments),
                accent: store.accent.color
            )
        }
    }
}

private struct HomeLessonDetailSheet: View {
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
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .center, spacing: 8) {
                                Text(currentLesson.subject).font(.title2.weight(.bold))
                                if currentLesson.isExtra {
                                    Text("Внешкол.")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(extraColor.opacity(0.2), in: Capsule())
                                        .foregroundStyle(extraColor)
                                }
                            }
                            if !currentLesson.startTime.isEmpty {
                                Label("\(currentLesson.startTime)–\(currentLesson.endTime)", systemImage: "clock")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            if let extra = extraModel, extra.isRecurring {
                                Label(extra.scheduleSummary, systemImage: "repeat")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            if !currentLesson.room.isEmpty {
                                Label(
                                    currentLesson.isExtra ? currentLesson.room : "Кабинет: \(currentLesson.room)",
                                    systemImage: currentLesson.isDistant ? "video" : "mappin.and.ellipse"
                                )
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            if !currentLesson.teacher.isEmpty {
                                Label(currentLesson.teacher, systemImage: "person")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 24)

                        let text = linkedHW.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n")
                        let display = text.isEmpty ? currentLesson.homeworkText : text
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(currentLesson.isExtra ? "Заметка" : "Домашнее задание").font(.headline)
                                Spacer()
                                if let hw = linkedHW.first {
                                    Button(hw.isDone ? "Сделано" : "Отметить") {
                                        store.toggleDone(hw)
                                    }
                                    .font(.subheadline.weight(.semibold))
                                    .glassButtonStyle(prominent: !hw.isDone)
                                }
                            }
                            Text(display.isEmpty ? (currentLesson.isExtra ? "Заметок нет." : "На этот урок ничего не задано.") : display)
                                .textSelection(.enabled)
                                .foregroundStyle(display.isEmpty ? .secondary : .primary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 24)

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
