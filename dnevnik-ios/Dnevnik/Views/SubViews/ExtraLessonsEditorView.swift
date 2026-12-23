import SwiftUI

struct ExtraLessonsEditorView: View {
    @EnvironmentObject private var store: DiaryStore
    @State private var showAdd = false
    @State private var editingLesson: ExtraLesson?

    var body: some View {
        ZStack {
            AmbientGlassBackdrop(accent: store.accent.color)

            List {
                if store.extraLessons.isEmpty {
                    Section {
                        VStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 32))
                                .foregroundStyle(store.accent.color.opacity(0.85))
                            Text("Пока нет внешкольных уроков")
                                .font(.headline)
                            Text("Добавь секции, кружки, тренировки или репетиторов — они появятся в расписании и на главной.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            Button {
                                showAdd = true
                            } label: {
                                Label("Добавить занятие", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .padding(.top, 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                } else {
                    Section("Твои занятия") {
                        ForEach(store.extraLessons) { item in
                            Button {
                                editingLesson = item
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: item.isDistant ? "video.fill" : "sparkles")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.indigo)
                                        .frame(width: 34, height: 34)
                                        .background(Color.indigo.opacity(0.16), in: Circle())

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text(item.scheduleSummary)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if !item.location.isEmpty || !item.teacher.isEmpty {
                                            Text([item.location, item.teacher].filter { !$0.isEmpty }.joined(separator: " · "))
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 2)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                store.removeExtraLesson(id: store.extraLessons[idx].id)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Внешкольные уроки")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddEditExtraLessonSheet(defaultDate: Date())
                .environmentObject(store)
        }
        .sheet(item: $editingLesson) { item in
            AddEditExtraLessonSheet(editing: item)
                .environmentObject(store)
        }
    }
}
