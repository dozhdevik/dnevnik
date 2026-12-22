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

// MARK: - Signature Liquid Glass Metaball Droplets («КАПЛИ · ДОМАШКА»)

enum HomeworkDaysLabel {
    static func text(for dueDate: Date?) -> String {
        guard let due = dueDate else { return "—" }
        let days = DateUtils.daysBetween(Date(), due)
        if days < 0 { return "проср." }
        if days == 0 { return "сегодня" }
        if days == 1 { return "завтра" }
        return "\(days) дн"
    }
}

/// Two plump oval droplets fused with a smooth liquid metaball neck (like `ВИ 11 дн ══ ВИ 4 дн`).
struct MetaballPairShape: InsettableShape {
    var gap: CGFloat = 18
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> MetaballPairShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > gap + 20, r.height > 10 else {
            return Capsule().path(in: r)
        }
        let h = r.height
        let halfW = (r.width - gap) / 2
        let midX = r.midX
        let leftRect = CGRect(x: r.minX, y: r.minY, width: halfW, height: h)
        let rightRect = CGRect(x: r.maxX - halfW, y: r.minY, width: halfW, height: h)

        var path = Path()
        // Outer capsules form the plump ovals
        path.addRoundedRect(in: leftRect, cornerSize: CGSize(width: h / 2, height: h / 2))
        path.addRoundedRect(in: rightRect, cornerSize: CGSize(width: h / 2, height: h / 2))

        // Concave liquid bridge smoothly joining the two ovals
        let anchorOffset = min(halfW * 0.34, 24)
        let lx = leftRect.maxX - anchorOffset
        let rx = rightRect.minX + anchorOffset
        let topY = r.minY + h * 0.04
        let botY = r.maxY - h * 0.04
        let neckPinch = h * 0.25

        var bridge = Path()
        bridge.move(to: CGPoint(x: lx, y: topY))
        bridge.addQuadCurve(
            to: CGPoint(x: rx, y: topY),
            control: CGPoint(x: midX, y: r.minY + neckPinch)
        )
        bridge.addLine(to: CGPoint(x: rx, y: botY))
        bridge.addQuadCurve(
            to: CGPoint(x: lx, y: botY),
            control: CGPoint(x: midX, y: r.maxY - neckPinch)
        )
        bridge.closeSubpath()
        path.addPath(bridge)
        return path
    }
}

/// Interactive single or fused-pair cluster of big oval Liquid Glass droplets.
struct HomeworkDropletCluster: View {
    let items: [HomeworkItem]
    let accent: Color
    let onToggleDone: (HomeworkItem) -> Void
    let onTrash: (HomeworkItem) -> Void

    private enum ClusterNode: Identifiable {
        case single(HomeworkItem)
        case pair(HomeworkItem, HomeworkItem)

        var id: String {
            switch self {
            case .single(let a): return "s_\(a.id)"
            case .pair(let a, let b): return "p_\(a.id)_\(b.id)"
            }
        }

        var slots: Int {
            switch self {
            case .single: return 1
            case .pair: return 2
            }
        }
    }

    private var nodes: [ClusterNode] {
        // Preserve subject grouping so multiple assignments of the same subject fuse together.
        var order: [String] = []
        var bySubject: [String: [HomeworkItem]] = [:]
        for item in items {
            let key = item.shortSubject.lowercased()
            if bySubject[key] == nil {
                order.append(key)
                bySubject[key] = []
            }
            bySubject[key]?.append(item)
        }
        var out: [ClusterNode] = []
        for key in order {
            let group = (bySubject[key] ?? []).sorted { $0.dueDateISO > $1.dueDateISO }
            var i = 0
            while i < group.count {
                if i + 1 < group.count {
                    out.append(.pair(group[i], group[i + 1]))
                    i += 2
                } else {
                    out.append(.single(group[i]))
                    i += 1
                }
            }
        }
        return out
    }

    private var rows: [[ClusterNode]] {
        var result: [[ClusterNode]] = []
        var current: [ClusterNode] = []
        var used = 0
        for node in nodes {
            if used + node.slots > 3 && !current.isEmpty {
                result.append(current)
                current = []
                used = 0
            }
            current.append(node)
            used += node.slots
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("КАПЛИ · ДОМАШКА")
                    .font(.caption.weight(.bold))
                    .tracking(1.6)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(items.count) \(DateUtils.plural(items.count, "ЗАДАНИЕ", "ЗАДАНИЯ", "ЗАДАНИЙ"))")
                    .font(.caption2.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            AdaptiveGlassContainer(spacing: 12) {
                VStack(spacing: 10) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 10) {
                            Spacer(minLength: 0)
                            ForEach(row) { node in
                                switch node {
                                case .single(let item):
                                    singleBlob(item)
                                case .pair(let first, let second):
                                    fusedPairBlob(first, second)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }

    private func singleBlob(_ item: HomeworkItem) -> some View {
        blobContent(item)
            .frame(width: 102, height: 66)
            .liquidGlass(
                in: Capsule(),
                tint: item.isDone ? Color.green.opacity(0.24) : accent.opacity(0.14),
                interactive: true
            )
            .contentShape(Capsule())
            .onTapGesture {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    onToggleDone(item)
                }
            }
            .contextMenu {
                blobMenu(for: item)
            } preview: {
                blobPreview(for: item)
            }
    }

    private func fusedPairBlob(_ first: HomeworkItem, _ second: HomeworkItem) -> some View {
        let gap: CGFloat = 16
        let halfW: CGFloat = 100
        let height: CGFloat = 66
        let allDone = first.isDone && second.isDone

        return HStack(spacing: gap) {
            blobContent(first)
                .frame(width: halfW, height: height)
                .contentShape(Capsule())
                .onTapGesture {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        onToggleDone(first)
                    }
                }
                .contextMenu {
                    blobMenu(for: first)
                } preview: {
                    blobPreview(for: first)
                }

            blobContent(second)
                .frame(width: halfW, height: height)
                .contentShape(Capsule())
                .onTapGesture {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        onToggleDone(second)
                    }
                }
                .contextMenu {
                    blobMenu(for: second)
                } preview: {
                    blobPreview(for: second)
                }
        }
        .frame(width: halfW * 2 + gap, height: height)
        .liquidGlass(
            in: MetaballPairShape(gap: gap),
            tint: allDone ? Color.green.opacity(0.24) : accent.opacity(0.18),
            interactive: true
        )
    }

    private func blobContent(_ item: HomeworkItem) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Text(item.shortSubject)
                    .font(.headline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .strikethrough(item.isDone, color: .secondary)
                    .foregroundStyle(item.isDone ? .secondary : .primary)

                if !item.attachments.isEmpty {
                    Image(systemName: "paperclip")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Text(item.isDone ? "готово" : HomeworkDaysLabel.text(for: item.dueDate))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(item.isDone ? Color.green : .secondary)
        }
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private func blobMenu(for item: HomeworkItem) -> some View {
        Button {
            onToggleDone(item)
        } label: {
            Label(item.isDone ? "Вернуть в активные" : "Отметить готовым", systemImage: item.isDone ? "arrow.uturn.backward" : "checkmark.circle")
        }
        Button {
            UIPasteboard.general.string = "\(item.subject): \(item.text)"
        } label: {
            Label("Скопировать ДЗ", systemImage: "doc.on.doc")
        }
        Button(role: .destructive) {
            onTrash(item)
        } label: {
            Label("В корзину", systemImage: "trash")
        }
    }

    private func blobPreview(for item: HomeworkItem) -> some View {
        HomeworkPreviewCard(
            subject: item.subject,
            dueLabel: item.dueDate.map { DateUtils.dayTitle($0) } ?? item.dueDateISO,
            text: item.text,
            teacher: "",
            room: "",
            isDone: item.isDone,
            attachments: item.attachments,
            accent: accent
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
