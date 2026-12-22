import SwiftUI

// MARK: - iOS 26 Liquid Glass Compatibility Layer

struct AdaptiveGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

struct AdaptiveGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let interactive: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let base: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            content
                .glassEffect(base, in: shape)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    @ViewBuilder
    private func fallback(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint {
                        shape.fill(tint.opacity(colorScheme == .dark ? 0.24 : 0.16))
                    }
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.32 : 0.72),
                                Color.white.opacity(colorScheme == .dark ? 0.08 : 0.18),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                }
            }
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(AdaptiveGlassModifier(shape: shape, tint: tint, interactive: interactive))
    }

    func liquidGlassCard(
        cornerRadius: CGFloat = 24,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(AdaptiveGlassModifier(
            shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
            tint: tint,
            interactive: interactive
        ))
    }

    @ViewBuilder
    func glassButtonStyle(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
        #else
        if prominent {
            self.buttonStyle(.borderedProminent)
        } else {
            self.buttonStyle(.bordered)
        }
        #endif
    }
}

// MARK: - Signature Liquid Glass Droplet (for Homework & Grades with Press-and-Hold Preview!)

struct HomeworkDroplet: View {
    let title: String
    let isDone: Bool
    let hasAttachments: Bool
    let accent: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "drop.fill")
                .font(.caption2.weight(.bold))
                .foregroundStyle(isDone ? Color.green : accent)

            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .strikethrough(isDone, color: .secondary)
                .foregroundStyle(isDone ? .secondary : .primary)

            if hasAttachments {
                Image(systemName: "paperclip")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .liquidGlass(
            in: Capsule(),
            tint: isDone ? Color.green.opacity(0.22) : accent.opacity(0.20),
            interactive: true
        )
    }
}

struct HomeworkPreviewCard: View {
    let subject: String
    let dueLabel: String
    let text: String
    let teacher: String
    let room: String
    let isDone: Bool
    let attachments: [AttachmentItem]
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(subject)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(dueLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: isDone ? "checkmark.circle.fill" : "drop.circle.fill")
                    .font(.title3)
                    .foregroundStyle(isDone ? Color.green : accent)
            }

            Divider()

            Text(text.isEmpty ? "Домашнее задание не указано" : text)
                .font(.body)
                .foregroundStyle(text.isEmpty ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)

            if !attachments.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(attachments) { att in
                        HStack(spacing: 6) {
                            Image(systemName: "paperclip")
                                .font(.caption)
                                .foregroundStyle(accent)
                            Text(att.title)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.top, 2)
            }

            if !teacher.isEmpty || !room.isEmpty {
                HStack(spacing: 12) {
                    if !room.isEmpty {
                        Label(room, systemImage: "door.left.hand.open")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !teacher.isEmpty {
                        Label(teacher, systemImage: "person")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(18)
        .frame(width: 310, alignment: .leading)
        .background(.regularMaterial)
    }
}

struct GradeDroplet: View {
    let value: String
    let weight: Int
    let scale: GradeScale
    var size: CGFloat = 34

    private var tierColor: Color {
        let firstPart = value.replacingOccurrences(of: "\\", with: "/").split(separator: "/").first.map(String.init) ?? value
        return GradeTheme.color(forValue: firstPart, scale: scale)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Text(value)
                .font(value.count >= 3 ? .caption.weight(.bold) : .subheadline.weight(.bold))
                .foregroundStyle(tierColor)
                .frame(minWidth: size, minHeight: size)
                .padding(.horizontal, value.count >= 3 ? 6 : 0)
                .liquidGlass(
                    in: Capsule(),
                    tint: tierColor.opacity(0.26),
                    interactive: true
                )

            if weight > 1 {
                Text("×\(weight)")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(tierColor, in: Capsule())
                    .offset(x: 4, y: -4)
            }
        }
    }
}

struct GradePreviewCard: View {
    let subject: String
    let value: String
    let weight: Int
    let dateText: String
    let workKind: String
    let comment: String
    let scale: GradeScale

    private var color: Color {
        let first = value.replacingOccurrences(of: "\\", with: "/").split(separator: "/").first.map(String.init) ?? value
        return GradeTheme.color(forValue: first, scale: scale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(value)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(subject)
                        .font(.headline)
                    Text(dateText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if weight > 1 {
                    Text("Вес ×\(weight)")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(color.opacity(0.18), in: Capsule())
                        .foregroundStyle(color)
                }
            }
            if !workKind.isEmpty {
                Label(workKind, systemImage: "doc.text")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
            if !comment.isEmpty {
                Text(comment)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .frame(width: 280, alignment: .leading)
        .background(.regularMaterial)
    }
}
