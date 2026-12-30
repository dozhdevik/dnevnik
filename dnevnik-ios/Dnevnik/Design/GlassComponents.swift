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
    static func daysUntil(_ dueDate: Date?) -> Int? {
        guard let due = dueDate else { return nil }
        return DateUtils.daysBetween(Date(), due)
    }

    static func text(for dueDate: Date?) -> String {
        guard let days = daysUntil(dueDate) else { return "—" }
        if days < 0 { return "проср." }
        if days == 0 { return "сегодня" }
        if days == 1 { return "завтра" }
        return "\(days) дн"
    }

    /// Closer deadline => larger, plumper droplet (both width and height scale smoothly).
    static func bubbleSize(for item: HomeworkItem) -> CGSize {
        if item.isDone {
            return CGSize(width: 86, height: 52)
        }
        guard let days = daysUntil(item.dueDate) else {
            return CGSize(width: 96, height: 60)
        }
        switch days {
        case ...0: return CGSize(width: 122, height: 78) // overdue or today: largest
        case 1:    return CGSize(width: 114, height: 72) // tomorrow
        case 2:    return CGSize(width: 104, height: 66)
        case 3:    return CGSize(width: 98, height: 62)
        case 4...6: return CGSize(width: 92, height: 58)
        default:   return CGSize(width: 84, height: 52)  // 7+ days: smallest
        }
    }

    static func tint(for item: HomeworkItem, accent: Color) -> Color {
        if item.isDone { return Color.green.opacity(0.24) }
        guard let days = daysUntil(item.dueDate) else { return accent.opacity(0.14) }
        if days < 0 { return Color.red.opacity(0.26) }
        if days == 0 { return Color.orange.opacity(0.26) }
        if days == 1 { return accent.opacity(0.26) }
        return accent.opacity(0.14)
    }
}

/// Two oval droplets (optionally different sizes!) fused with a smooth liquid metaball neck.
struct MetaballPairShape: InsettableShape {
    var leftSize: CGSize
    var rightSize: CGSize
    var gap: CGFloat = 16
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> MetaballPairShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > gap + 20, r.height > 12 else {
            return Capsule().path(in: r)
        }
        let maxH = max(1, max(leftSize.height, rightSize.height))
        let lh = max(12, min(r.height, r.height * (leftSize.height / maxH)))
        let rh = max(12, min(r.height, r.height * (rightSize.height / maxH)))
        let totalBaseW = max(1, leftSize.width + rightSize.width + gap)
        let scaleX = r.width / totalBaseW
        let lw = max(12, leftSize.width * scaleX)
        let rw = max(12, rightSize.width * scaleX)
        let actualGap = gap * scaleX

        let leftRect = CGRect(x: r.minX, y: r.midY - lh / 2, width: lw, height: lh)
        let rightRect = CGRect(x: r.minX + lw + actualGap, y: r.midY - rh / 2, width: rw, height: rh)

        var path = Path()
        path.addRoundedRect(in: leftRect, cornerSize: CGSize(width: lh / 2, height: lh / 2))
        path.addRoundedRect(in: rightRect, cornerSize: CGSize(width: rh / 2, height: rh / 2))

        // Concave liquid bridge smoothly joining left & right ovals of possibly different heights
        let lOffset = min(lw * 0.34, 22)
        let rOffset = min(rw * 0.34, 22)
        let lx = leftRect.maxX - lOffset
        let rx = rightRect.minX + rOffset
        let midX = (leftRect.maxX + rightRect.minX) / 2
        let minH = min(lh, rh)

        let lTopY = leftRect.minY + lh * 0.06
        let rTopY = rightRect.minY + rh * 0.06
        let lBotY = leftRect.maxY - lh * 0.06
        let rBotY = rightRect.maxY - rh * 0.06

        let avgTopY = (lTopY + rTopY) / 2
        let avgBotY = (lBotY + rBotY) / 2
        let pinch = minH * 0.22

        var bridge = Path()
        bridge.move(to: CGPoint(x: lx, y: lTopY))
        bridge.addQuadCurve(
            to: CGPoint(x: rx, y: rTopY),
            control: CGPoint(x: midX, y: avgTopY + pinch)
        )
        bridge.addLine(to: CGPoint(x: rx, y: rBotY))
        bridge.addQuadCurve(
            to: CGPoint(x: lx, y: lBotY),
            control: CGPoint(x: midX, y: avgBotY - pinch)
        )
        bridge.closeSubpath()
        path.addPath(bridge)
        return path
    }
}

/// Interactive single or fused-pair cluster of Liquid Glass droplets scaled by deadline urgency.
struct HomeworkDropletCluster: View {
    let items: [HomeworkItem]
    let accent: Color
    let onToggleDone: (HomeworkItem) -> Void
    let onTrash: (HomeworkItem) -> Void

    private let pairGap: CGFloat = 16
    private let itemSpacing: CGFloat = 10
    private let maxRowWidth: CGFloat = 352

    private enum ClusterNode: Identifiable {
        case single(HomeworkItem)
        case pair(HomeworkItem, HomeworkItem)

        var id: String {
            switch self {
            case .single(let a): return "s_\(a.id)"
            case .pair(let a, let b): return "p_\(a.id)_\(b.id)"
            }
        }

        func width(pairGap: CGFloat) -> CGFloat {
            switch self {
            case .single(let a):
                return HomeworkDaysLabel.bubbleSize(for: a).width
            case .pair(let a, let b):
                return HomeworkDaysLabel.bubbleSize(for: a).width
                    + pairGap
                    + HomeworkDaysLabel.bubbleSize(for: b).width
            }
        }
    }

    private var nodes: [ClusterNode] {
        // Group same subject together so pairs fuse into liquid metaballs; sort urgent groups first.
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
        var usedWidth: CGFloat = 0
        for node in nodes {
            let w = node.width(pairGap: pairGap)
            let needed = current.isEmpty ? w : (usedWidth + itemSpacing + w)
            if needed > maxRowWidth && !current.isEmpty {
                result.append(current)
                current = [node]
                usedWidth = w
            } else {
                current.append(node)
                usedWidth = needed
            }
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
                        HStack(alignment: .center, spacing: itemSpacing) {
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
        let size = HomeworkDaysLabel.bubbleSize(for: item)
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                onToggleDone(item)
            }
        } label: {
            blobContent(item, size: size)
                .frame(width: size.width, height: size.height)
                .liquidGlass(
                    in: Capsule(),
                    tint: HomeworkDaysLabel.tint(for: item, accent: accent),
                    interactive: false
                )
        }
        .buttonStyle(DropletPressStyle())
        .contentShape(Capsule())
        .contentShape(.contextMenuPreview, Capsule())
        .contextMenu {
            blobMenu(for: item)
        } preview: {
            blobPreview(for: item)
        }
    }

    private func fusedPairBlob(_ first: HomeworkItem, _ second: HomeworkItem) -> some View {
        let s1 = HomeworkDaysLabel.bubbleSize(for: first)
        let s2 = HomeworkDaysLabel.bubbleSize(for: second)
        let maxH = max(s1.height, s2.height)
        let urgentItem: HomeworkItem = {
            let d1 = HomeworkDaysLabel.daysUntil(first.dueDate) ?? 99
            let d2 = HomeworkDaysLabel.daysUntil(second.dueDate) ?? 99
            if first.isDone && second.isDone { return first }
            if first.isDone { return second }
            if second.isDone { return first }
            return d1 <= d2 ? first : second
        }()

        return HStack(alignment: .center, spacing: pairGap) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    onToggleDone(first)
                }
            } label: {
                blobContent(first, size: s1)
                    .frame(width: s1.width, height: s1.height)
            }
            .buttonStyle(DropletPressStyle())
            .contentShape(Capsule())
            .contentShape(.contextMenuPreview, Capsule())
            .contextMenu {
                blobMenu(for: first)
            } preview: {
                blobPreview(for: first)
            }

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    onToggleDone(second)
                }
            } label: {
                blobContent(second, size: s2)
                    .frame(width: s2.width, height: s2.height)
            }
            .buttonStyle(DropletPressStyle())
            .contentShape(Capsule())
            .contentShape(.contextMenuPreview, Capsule())
            .contextMenu {
                blobMenu(for: second)
            } preview: {
                blobPreview(for: second)
            }
        }
        .frame(width: s1.width + pairGap + s2.width, height: maxH)
        .liquidGlass(
            in: MetaballPairShape(leftSize: s1, rightSize: s2, gap: pairGap),
            tint: HomeworkDaysLabel.tint(for: urgentItem, accent: accent),
            interactive: false
        )
    }

    private func blobContent(_ item: HomeworkItem, size: CGSize) -> some View {
        let isBig = size.height >= 70
        let isSmall = size.height <= 56
        let titleFont: Font = isBig ? .title3.weight(.bold) : (isSmall ? .subheadline.weight(.bold) : .headline.weight(.bold))
        let subFont: Font = isBig ? .caption.weight(.semibold) : .caption2.weight(.semibold)
        let days = HomeworkDaysLabel.daysUntil(item.dueDate)
        let subColor: Color = {
            if item.isDone { return .green }
            if let d = days {
                if d < 0 { return .red }
                if d == 0 { return .orange }
            }
            return .secondary
        }()

        return VStack(spacing: isBig ? 3 : 2) {
            HStack(spacing: 3) {
                Text(item.shortSubject)
                    .font(titleFont)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .strikethrough(item.isDone, color: .secondary)
                    .foregroundStyle(item.isDone ? .secondary : .primary)

                if !item.attachments.isEmpty {
                    Image(systemName: "paperclip")
                        .font(.system(size: isSmall ? 8 : 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Text(item.isDone ? "готово" : HomeworkDaysLabel.text(for: item.dueDate))
                .font(subFont)
                .foregroundStyle(subColor)
        }
        .padding(.horizontal, 8)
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
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct DropletPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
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
    var originalValue: String? = nil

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
                    if let orig = originalValue, !orig.isEmpty, orig != value {
                        Text("В оригинале: \(orig)")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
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
