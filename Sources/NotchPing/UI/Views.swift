import NotchPingCore
import SwiftUI

// MARK: - Root

struct NotchRootView: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        let size = model.bodySize
        let topR = model.topRadius
        let botR = model.bottomRadius

        ZStack(alignment: .top) {
            NotchShape(topR: topR, botR: botR)
                .fill(.black)
                .frame(width: size.width + topR * 2, height: size.height)
                .shadow(color: .black.opacity(model.state == .idle ? 0 : 0.35), radius: 12, y: 5)

            content
                .frame(width: size.width, height: size.height, alignment: .top)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: botR, bottomTrailingRadius: botR))
        }
        .opacity(model.isVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: model.layoutKey)
        .animation(.easeInOut(duration: 0.25), value: model.isVisible)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    /// Each state is laid out at its final, fixed size. So while the container grows or
    /// shrinks, the content doesn't reflow: the container just reveals or covers it.
    /// All three contents are always mounted; only their opacity changes (more predictable than an
    /// insert/remove transition): it fades out fast and fades in shortly after the container starts.
    private var content: some View {
        ZStack(alignment: .top) {
            layer(.idle) {
                IdleView(model: model)
            }
            layer(.peek) {
                if let item = model.latest {
                    PeekView(item: item, metrics: model.metrics)
                        .contentShape(Rectangle())
                        .onTapGesture { model.activate(item.id) }
                        .id(item.id)
                }
            }
            layer(.expanded) {
                ExpandedView(model: model)
            }
        }
    }

    private func layer<V: View>(_ target: NotchState, @ViewBuilder _ view: () -> V) -> some View {
        let shown = model.state == target
        let fixed = model.bodySize(for: target)
        return view()
            .frame(width: fixed.width, height: fixed.height, alignment: .top)
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.97, anchor: .top)
            .allowsHitTesting(shown)
            .animation(
                shown ? .easeOut(duration: 0.22).delay(0.1) : .easeIn(duration: 0.16),
                value: model.state
            )
    }
}

// MARK: - App icon (real if known, symbol otherwise)

struct AppIconView: View {
    let item: NotchItem
    let size: CGFloat

    var body: some View {
        if let icon = item.icon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        } else {
            Image(systemName: item.style.symbol)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(item.style.color.gradient))
        }
    }
}

// MARK: - Idle (count badge when there are unread ones)

/// Icons of apps with unread notifications (one per app). If they don't fit, they overlap; if many,
/// the two most recent and "+N" are shown.
struct AppIconStack: View {
    let apps: [NotchItem]
    private let size: CGFloat = 16

    var body: some View {
        let overflow = apps.count > 3
        let shown = Array(apps.prefix(overflow ? 2 : 3))
        // two icons: apart; three or more: overlapping with a black ring
        let step: CGFloat = shown.count == 2 && !overflow ? size + 4 : size - 4
        let overlapping = step < size

        HStack(spacing: 3) {
            ZStack(alignment: .leading) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                    AppIconView(item: item, size: size)
                        .opacity(item.read ? 0.45 : 1)  // already seen: dimmed
                        .background(
                            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                                .fill(.black).padding(overlapping ? -1.5 : 0)
                        )
                        .offset(x: CGFloat(index) * step)
                        .zIndex(Double(shown.count - index))  // most recent on top
                }
            }
            .frame(width: size + step * CGFloat(max(0, shown.count - 1)), alignment: .leading)
            if overflow {
                Text("+\(apps.count - 2)")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize()
            }
        }
    }
}

struct IdleView: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        // Side = the black piece sticking out on each side of the physical notch.
        // The count is centered on the right one; the center (notch) has no pixels.
        let ear = max(0, (model.bodySize(for: .idle).width - model.metrics.width) / 2)
        let count = model.unreadCount
        let apps = model.idleApps

        HStack(spacing: 0) {
            ZStack {
                if !apps.isEmpty { AppIconStack(apps: apps) }
            }
            .frame(width: ear)
            Color.clear.frame(width: model.metrics.width)
            ZStack {
                if count > 0 { UnreadBadge(count: count) }
            }
            .frame(width: ear)
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Peek

struct PeekView: View {
    let item: NotchItem
    let metrics: NotchMetrics

    var body: some View {
        VStack(spacing: 0) {
            // Notch row: icon on the left, app on the right, gap in the middle.
            HStack(spacing: 0) {
                HStack {
                    AppIconView(item: item, size: 20)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)

                Spacer().frame(width: metrics.width)

                HStack {
                    Spacer(minLength: 0)
                    Text(item.app)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .frame(height: metrics.height)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !item.body.isEmpty {
                    Text(item.body)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(6)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Expanded

struct ExpandedView: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack {
                    Text("Notifications")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                        .fixedSize()
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)

                Spacer().frame(width: model.metrics.width)

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if model.effectiveMode != .normal {
                        Text(model.effectiveMode.label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange.opacity(0.9))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    if !model.items.isEmpty {
                        Button("Clear") { model.clearAll() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 22)
            .frame(height: model.metrics.height)

            if model.items.isEmpty {
                Text("All caught up")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(maxWidth: .infinity)
                    .frame(height: model.listHeight)
            } else if model.listScrolls {
                ScrollView(.vertical, showsIndicators: false) { rows }
                    .frame(height: model.listHeight)
            } else {
                rows.frame(height: model.listHeight, alignment: .top)
            }

            Spacer(minLength: 0)
        }
    }

    private var rows: some View {
        VStack(spacing: NotchModel.rowSpacing) {
            ForEach(model.items) { item in
                ItemRow(
                    item: item,
                    height: model.rowHeight(item),
                    hidden: model.isHidden(item),
                    replying: model.replyingID == item.id,
                    replyText: $model.replyText,
                    replyStatus: model.replyStatus,
                    onDismiss: { model.dismiss(item.id) },
                    onTap: { model.activate(item.id) },
                    onAction: { model.performAction(item.id, label: $0) },
                    onStartReply: { model.startReply(item.id) },
                    onSend: { model.sendReply() },
                    onCancelReply: { model.cancelReply() }
                )
            }
        }
        .padding(.horizontal, 14)
    }
}

struct ItemRow: View {
    let item: NotchItem
    let height: CGFloat
    let hidden: Bool
    let replying: Bool
    @Binding var replyText: String
    let replyStatus: NotchModel.ReplyStatus
    let onDismiss: () -> Void
    let onTap: () -> Void
    let onAction: (String) -> Void
    let onStartReply: () -> Void
    let onSend: () -> Void
    let onCancelReply: () -> Void
    @FocusState private var fieldFocused: Bool

    static func ago(_ date: Date, now: Date) -> String {
        let s = max(0, Int(now.timeIntervalSince(date)))
        switch s {
        case ..<15: return String(localized: "now")
        case ..<60: return String(localized: "\(s) s ago")
        case ..<3600: return String(localized: "\(s / 60) min ago")
        case ..<86400: return String(localized: "\(s / 3600) h ago")
        default: return String(localized: "\(s / 86400) d ago")
        }
    }

    private func pill(_ text: String, systemImage: String? = nil, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 9.5, weight: .semibold)) }
                Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(.white.opacity(prominent ? 1 : 0.85))
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(prominent ? Color.accentColor.opacity(0.85) : .white.opacity(0.13)))
        }
        .buttonStyle(.plain)
    }

    /// The notification's native buttons or, when replying, the text field.
    @ViewBuilder private var actionBar: some View {
        if replying {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    TextField("Write a reply…", text: $replyText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().fill(.white.opacity(0.13)))
                        .focused($fieldFocused)
                        .disabled(replyStatus == .sending)
                        .onSubmit(onSend)
                        .onExitCommand(perform: onCancelReply)
                        .onAppear { fieldFocused = true }
                    if replyStatus == .sending {
                        ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 22, height: 22)
                    } else {
                        pill(String(localized: "Send"), systemImage: "paperplane.fill", prominent: true, action: onSend)
                        Button(action: onCancelReply) {
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.5)).frame(width: 18, height: 22)
                        }.buttonStyle(.plain)
                    }
                }
                if case .failed(let message) = replyStatus {
                    Text(message).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2)
                }
            }
        } else {
            HStack(spacing: 6) {
                if item.canReply { pill(String(localized: "Reply"), systemImage: "arrowshape.turn.up.left.fill", action: onStartReply) }
                ForEach(item.actions, id: \.self) { label in pill(label) { onAction(label) } }
                Spacer(minLength: 0)
            }
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(item: item, size: 30)

            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .top, spacing: 6) {
                    Text(hidden ? (item.app.isEmpty ? String(localized: "Notification") : item.app) : item.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 20)) { context in
                        Text(Self.ago(item.date, now: context.date))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.4))
                            .fixedSize()
                    }
                }
                if hidden {
                    Label("Hidden content · click to show", systemImage: "eye.slash")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                } else if !item.body.isEmpty {
                    Text(item.body)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !hidden, item.hasActionBar {
                    actionBar.padding(.top, 5)
                }
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .frame(height: height)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.07)))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture(perform: onTap)
    }
}
