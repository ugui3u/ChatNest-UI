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
        }
        return UIImage(resource: asset)
    }
}

struct ToolGrid: View {
    @ObservedObject var model: Workspace
    @State private var sorting = false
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

    var body: some View {
        ScrollView {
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
                            sorting = true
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
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .contentMargins(.top, model.insets.top + 62, for: .scrollContent)
        .contentMargins(.bottom, model.barBottom + 55, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if model.matches.isEmpty {
                Text("没有匹配的项目").foregroundStyle(.secondary).allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("toolsGrid")
        .sheet(isPresented: $sorting) {
            NavigationStack {
                List {
                    ForEach(model.order) { card in
                        Label {
                            Text(card.rawValue)
                        } icon: {
                            Image(uiImage: card.icon)
                        }
                    }
                    .onMove { model.order.move(fromOffsets: $0, toOffset: $1) }
                }.environment(\.editMode, .constant(.active))
                    .navigationTitle("重新排序").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("完成") { sorting = false } }
            }
        }
    }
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
