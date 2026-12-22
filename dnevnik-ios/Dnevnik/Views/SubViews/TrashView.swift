import SwiftUI

struct TrashView: View {
    @EnvironmentObject private var store: DiaryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientGlassBackdrop(accent: store.accent.color)

                if store.trashedHomework.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "trash")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("Корзина пуста")
                            .font(.headline)
                    }
                } else {
                    List {
                        ForEach(store.trashedHomework) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.subject)
                                    .font(.subheadline.weight(.bold))
                                Text(item.text)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                HStack(spacing: 14) {
                                    Button("Восстановить") {
                                        store.restoreFromTrash(item)
                                    }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(store.accent.color)

                                    if item.isManual {
                                        Button("Удалить навсегда", role: .destructive) {
                                            store.deleteForever(item)
                                        }
                                        .font(.caption.weight(.semibold))
                                    }
                                }
                                .padding(.top, 4)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Корзина ДЗ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !store.trashedHomework.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Очистить", role: .destructive) {
                            store.emptyTrash()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
