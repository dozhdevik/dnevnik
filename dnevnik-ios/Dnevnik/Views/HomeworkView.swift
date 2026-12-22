import SwiftUI

enum HomeworkFilter: String, CaseIterable, Identifiable {
    case active = "Активные"
    case tomorrow = "Завтра"
    case done = "Готово"
    case all = "Все"

    var id: String { rawValue }
}

struct HomeworkView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var filter: HomeworkFilter = .active
    @State private var searchText = ""
    @State private var showAdd = false
    @State private var showTrash = false

    private var filtered: [HomeworkItem] {
        let tomorrow = DateUtils.addingDays(1, to: Date())
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.activeHomework.filter { item in
            switch filter {
            case .active: if item.isDone { return false }
            case .done: if !item.isDone { return false }
            case .tomorrow:
                guard let d = item.dueDate, DateUtils.isSameDay(d, tomorrow) else { return false }
            case .all: break
            }
            if q.isEmpty { return true }
            return item.subject.lowercased().contains(q) || item.text.lowercased().contains(q)
        }
    }

    private var grouped: [(dateKey: String, title: String, items: [HomeworkItem])] {
        let dict = Dictionary(grouping: filtered) { $0.dueDateISO.isEmpty ? "Без срока" : $0.dueDateISO }
        return dict.keys.sorted().map { key in
            let title = DateUtils.parseDate(key).map { DateUtils.dayTitle($0) } ?? key
            return (key, title, dict[key] ?? [])
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        filterChips

                        // Compact interactive droplet cloud (HOLD any droplet to peek!)
                        if !filtered.isEmpty && searchText.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Задержи каплю, чтобы посмотреть задание")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    AdaptiveGlassContainer(spacing: 8) {
                                        HStack(spacing: 8) {
                                            ForEach(filtered.prefix(14)) { item in
                                                HomeworkDroplet(
                                                    title: item.shortSubject,
                                                    isDone: item.isDone,
                                                    hasAttachments: !item.attachments.isEmpty,
                                                    accent: store.accent.color
                                                )
                                                .onTapGesture {
                                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                                        store.toggleDone(item)
                                                    }
                                                }
                                                .contextMenu {
                                                    hwActions(for: item)
                                                } preview: {
                                                    HomeworkPreviewCard(
                                                        subject: item.subject,
                                                        dueLabel: item.dueDate.map { DateUtils.dayTitle($0) } ?? item.dueDateISO,
                                                        text: item.text,
                                                        teacher: "",
                                                        room: "",
                                                        isDone: item.isDone,
                                                        attachments: item.attachments,
                                                        accent: store.accent.color
                                                    )
                                                }
                                            }
                                        }
                                        .padding(.vertical, 2)
                                    }
                                }
                            }
                        }

                        if grouped.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: filter == .done ? "checkmark.seal" : "drop")
                                    .font(.system(size: 38))
                                    .foregroundStyle(store.accent.color.opacity(0.7))
                                Text(filter == .done ? "Пока ничего не отмечено" : "Заданий нет")
                                    .font(.headline)
                                Text("Нажми «+», чтобы добавить своё задание.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(32)
                            .liquidGlassCard(cornerRadius: 24)
                        } else {
                            ForEach(grouped, id: \.dateKey) { section in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(section.title)
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 4)

                                    ForEach(section.items) { item in
                                        HomeworkRowCard(item: item)
                                            .contextMenu {
                                                hwActions(for: item)
                                            } preview: {
                                                HomeworkPreviewCard(
                                                    subject: item.subject,
                                                    dueLabel: section.title,
                                                    text: item.text,
                                                    teacher: "",
                                                    room: "",
                                                    isDone: item.isDone,
                                                    attachments: item.attachments,
                                                    accent: store.accent.color
                                                )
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
                    await store.syncNow()
                }
            }
            .navigationTitle("Домашка")
            .searchable(text: $searchText, prompt: "Поиск по предмету или тексту")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.trashedHomework.isEmpty {
                        Button {
                            showTrash = true
                        } label: {
                            Label("\(store.trashedHomework.count)", systemImage: "trash")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddHomeworkSheet(defaultDate: DateUtils.addingDays(1, to: Date()))
                    .environmentObject(store)
            }
            .sheet(isPresented: $showTrash) {
                TrashView()
                    .environmentObject(store)
            }
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            AdaptiveGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(HomeworkFilter.allCases) { item in
                        let selected = filter == item
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                filter = item
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(selected ? .white : .primary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .liquidGlass(in: Capsule(), tint: selected ? store.accent.color : nil, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func hwActions(for item: HomeworkItem) -> some View {
        Button {
            store.toggleDone(item)
        } label: {
            Label(item.isDone ? "Вернуть в активные" : "Отметить готовым", systemImage: item.isDone ? "arrow.uturn.backward" : "checkmark.circle")
        }
        Button {
            UIPasteboard.general.string = "\(item.subject): \(item.text)"
        } label: {
            Label("Скопировать", systemImage: "doc.on.doc")
        }
        Button(role: .destructive) {
            store.moveToTrash(item)
        } label: {
            Label("В корзину", systemImage: "trash")
        }
    }
}

private struct HomeworkRowCard: View {
    @EnvironmentObject private var store: DiaryStore
    let item: HomeworkItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    store.toggleDone(item)
                }
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? Color.green : store.accent.color)
                    .padding(.top, 2)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(item.subject)
                        .font(.subheadline.weight(.bold))
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? .secondary : .primary)
                    if item.isManual {
                        Text("Своё")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(store.accent.color.opacity(0.18), in: Capsule())
                            .foregroundStyle(store.accent.color)
                    }
                    Spacer()
                }
                Text(item.text.isEmpty ? "Без текста" : item.text)
                    .font(.subheadline)
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)

                if !item.attachments.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(item.attachments) { att in
                                if let url = URL(string: att.url) {
                                    Link(destination: url) {
                                        Label(att.title, systemImage: "paperclip")
                                            .font(.caption.weight(.medium))
                                            .lineLimit(1)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .liquidGlass(in: Capsule(), tint: store.accent.color.opacity(0.14), interactive: true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 22, tint: item.isDone ? Color.green.opacity(0.10) : nil)
    }
}
