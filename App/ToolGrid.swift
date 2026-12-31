import SwiftUI

extension ToolCard {
    @MainActor var icon: UIImage {
        let asset: ImageResource
        switch self {
        case .codex: asset = .cardCodex
        case .projects: asset = .cardFolder
        case .library: asset = .cardLibrary
        case .images: asset = .cardImages
        case .tasks: asset = .cardTasks
        case .plugins: asset = .cardPlugins
        case .customize: asset = .cardCustomize
        case .finances: asset = .cardFinance
        case .sites: asset = .cardSites
        case .usage: asset = .cardUsage
        }
        return UIImage(resource: asset)
    }
}

struct ToolGrid: View {
    @ObservedObject var model: Workspace
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 2)
    private func tile(_ card: ToolCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(card.rawValue).font(.system(size: 17, weight: .medium)).offset(y: 1)
            Spacer()
            Image(uiImage: card.icon).accessibilityHidden(true)
        }.padding(20).frame(maxWidth: .infinity, alignment: .leading).frame(height: 118)
            .background(Color(uiColor: Nest.bar), in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.primary.opacity(0.095)))
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 24))
    }

    // Keep the dragged card under the finger while the other slots close up.
    private struct Lift {
        let card: ToolCard
        let anchor: CGPoint
        var center: CGPoint
    }
    @State private var lift: Lift?

    private func center(_ slot: Int, width: CGFloat) -> CGPoint {
        CGPoint(x: CGFloat(slot % 2) * (width + 16) + width / 2, y: CGFloat(slot / 2) * 134 + 59)
    }

    private var editingGrid: some View {
        GeometryReader { bounds in
            let width = (bounds.size.width - 16) / 2
            ZStack(alignment: .topLeading) {
                ForEach(model.order) { card in
                    let index = model.order.firstIndex(of: card) ?? 0
                    let raised = lift?.card == card
                    tile(card)
                        .frame(width: width)
                        .shadow(color: .black.opacity(raised ? 0.18 : 0.065), radius: raised ? 12 : 19, y: 5)
                        .modifier(SortWiggle())
                        .scaleEffect(raised ? 1.065 : 1)
                        .position(raised ? (lift?.center ?? .zero) : center(index, width: width))
                        .zIndex(raised ? 1 : 0)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(card.rawValue)
                        .accessibilityIdentifier("sort-" + card.rawValue)
                        .accessibilityValue("第 \(index + 1) 位")
                        .accessibilityAdjustableAction { direction in
                            model.moveTool(card, to: index + (direction == .increment ? 1 : -1))
                        }
                }
                TilePress { state, point in
                    @MainActor func slot(_ p: CGPoint) -> Int {
                        let row = max(0, Int((p.y + 8) / 134))
                        return min(model.order.count - 1, 2 * row + (p.x > bounds.size.width / 2 ? 1 : 0))
                    }
                    switch state {
                    case .began:
                        let i = slot(point)
                        let origin = center(i, width: width)
                        guard abs(point.x - origin.x) < width / 2, abs(point.y - origin.y) < 59 else { return }
                        let anchor = CGPoint(x: origin.x - point.x, y: origin.y - point.y)
                        withAnimation(.snappy(duration: 0.19)) {
                            lift = Lift(card: model.order[i], anchor: anchor, center: origin)
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    case .changed:
                        guard var active = lift else { return }
                        active.center = CGPoint(x: point.x + active.anchor.x, y: point.y + active.anchor.y)
                        lift = active
                        withAnimation(.snappy(duration: 0.25)) {
                            model.moveTool(active.card, to: slot(active.center))
                        }
                    default:
                        withAnimation(.spring(duration: 0.31, bounce: 0.16)) { lift = nil }
                    }
                }.zIndex(2)
            }
        }.frame(height: CGFloat((model.order.count + 1) / 2) * 134 - 16)
            .onDisappear { lift = nil }
    }

    var body: some View {
        ScrollView {
            if model.sortingTools {
                editingGrid
            } else {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(model.matches) { card in
                        Button {
                            model.choose?(card)
                        } label: {
                            tile(card).background(
                                RoundedRectangle(cornerRadius: 24).fill(Color(uiColor: Nest.bar)).shadow(
                                    color: .black.opacity(0.065), radius: 19, y: 5))
                        }
                        .accessibilityIdentifier("tool-" + card.rawValue)
                        .contextMenu {
                            Button {
                                withAnimation(.easeInOut(duration: 0.24)) { model.sortingTools = true }
                            } label: {
                                Label("重新排序", image: .sdkIo)
                            }
                            Button {
                                model.pinned = model.pinned == card ? nil : card
                            } label: {
                                Label(
                                    model.pinned == card ? "取消置顶" : "置顶到标签栏",
                                    image: model.pinned == card ? .sdkUnpin : .sdkPin)
                            }
                        } preview: {
                            tile(card).frame(width: 174).scaleEffect(1.14).frame(width: 198, height: 135)
                        }
                    }
                }
                if !model.matches.isEmpty {
                    Text("长按某个项目即可将其置顶到标签栏").font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 20)
                }
            }
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .contentMargins(.top, model.insets.top + 62, for: .scrollContent)
        .contentMargins(.bottom, model.barBottom + (model.sortingTools ? 0 : 55), for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if model.matches.isEmpty {
                Text("没有匹配的项目").foregroundStyle(.secondary).allowsHitTesting(false)
            }
        }
        // Header and search animate independently. Crossfading two grids washes out every card.
        .transaction(value: model.sortingTools) { $0.animation = nil }
        .accessibilityIdentifier("toolsGrid")
    }
}

// Keep the phase with the card as it moves between slots, including while lifted.
private struct SortWiggle: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var delay = Double.random(in: 0...0.18)
    @State private var clockwise = false

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.rotationEffect(.degrees(clockwise ? 0.7 : -0.7))
                .onAppear {
                    withAnimation(.easeInOut(duration: 0.18).repeatForever(autoreverses: true).delay(delay)) {
                        clockwise = true
                    }
                }
                .onDisappear { clockwise = false }
        }
    }
}

// A short hold lifts the tile. A quick swipe still scrolls the grid.
private struct TilePress: UIViewRepresentable {
    let action: (UIGestureRecognizer.State, CGPoint) -> Void

    final class Handler: UIView {
        var action: ((UIGestureRecognizer.State, CGPoint) -> Void)?
        @objc func handle(_ press: UILongPressGestureRecognizer) {
            action?(press.state, press.location(in: self))
        }
    }

    func makeUIView(context: Context) -> Handler {
        let view = Handler()
        let press = UILongPressGestureRecognizer(target: view, action: #selector(Handler.handle))
        press.minimumPressDuration = 0.16
        view.addGestureRecognizer(press)
        return view
    }

    func updateUIView(_ view: Handler, context: Context) { view.action = action }
}

struct ToolDetail: View {
    @ObservedObject var model: Workspace
    let card: ToolCard
    @State private var title = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Group {
                if card == .projects {
                    List {
                        Section("本次使用期间保留") {
                            HStack {
                                TextField("项目名称", text: $title)
                                Button("创建") {
                                    model.projects.append(title.trimmingCharacters(in: .whitespacesAndNewlines))
                                    title = ""
                                }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                        ForEach(model.projects.indices, id: \.self) { Text(model.projects[$0]) }
                            .onDelete { model.projects.remove(atOffsets: $0) }
                    }
                } else {
                    VStack(spacing: 16) {
                        Image(uiImage: card.icon).resizable().frame(width: 56, height: 56)
                        Text(card.rawValue).font(.title2.bold())
                        Text("本地预览版尚未接入这项服务。").foregroundStyle(.secondary)
                        Button(model.pinned == card ? "取消置顶" : "置顶到标签栏") {
                            model.pinned = model.pinned == card ? nil : card
                        }.buttonStyle(.bordered)
                    }
                }
            }.navigationTitle(card.rawValue).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { dismiss() } }
        }
    }
}
