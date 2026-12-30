import SwiftUI

/// Device preferences stay separate from account and model configuration.
struct GeneralOptions: Codable, Equatable {
    enum Start: String, CaseIterable, Codable {
        case last = "上次使用的页面", chat = "聊天", codex = "Codex", kernel = "Kernel"
    }

    static let levels = ["低", "中", "高", "极高", "Max", "Ultra"]
    var start = Start.last
    var autocorrect = true
    var haptics = false
    var visual = "默认"
    var suggestions = true
    var trends = true
    var librarySearch = true
    var demoSearch = true
    var predictions = true
    var reasoning = Set(levels)
    var higherIntelligence = true
}

struct GeneralGroup<Content: View>: View {
    var title = ""
    var footer = ""
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title).font(.system(size: 17, weight: .medium)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 20)
            }
            PreferencePanel { content() }
            if !footer.isEmpty {
                Text(footer).font(.system(size: 13)).foregroundStyle(.secondary).lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 22, alignment: .topLeading).padding(.horizontal, 20)
            }
        }
    }
}

struct GeneralRow: View {
    let title: String
    var value = ""
    var dot: UIColor?
    var arrow: ImageResource? = .sdkChevronUpDown

    var body: some View {
        HStack(spacing: 0) {
            Text(title).layoutPriority(1)
            Spacer(minLength: 6)
            if let dot {
                Circle().fill(Color(uiColor: dot)).frame(width: 11, height: 11).padding(.trailing, 6)
            }
            Text(value).foregroundStyle(Color(uiColor: .secondaryLabel)).lineLimit(1)
            if let arrow {
                Image(arrow).renderingMode(.template)
                    .foregroundStyle(arrow == .sdkChevronRight ? Color(uiColor: .tertiaryLabel) : Color.secondary)
                    .padding(.leading, arrow == .sdkChevronRight ? 6 : 2)
            }
        }.padding(.leading, 20).padding(.trailing, arrow == nil ? 16 : 14)
            .frame(minHeight: 54).contentShape(Rectangle())
    }
}

/// A full-row button with a menu attached to the trailing value, as in the iOS picker.
private struct GeneralMenu: UIViewRepresentable {
    let title: String
    let value: String
    var identifier: String? = nil
    let actions: [UIAction]

    // The visible menu aligns to the inset control. Its hit area includes the row margins.
    final class Row: UIView {
        let button = RowButton()
        override func layoutSubviews() {
            super.layoutSubviews()
            button.frame = bounds.insetBy(dx: 16, dy: 11)
        }
    }

    final class RowButton: UIButton {
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            bounds.insetBy(dx: -16, dy: -11).contains(point)
        }
        override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
            CGPoint(x: bounds.maxX, y: bounds.midY)
        }
    }

    func makeUIView(context: Context) -> Row {
        let row = Row()
        row.button.showsMenuAsPrimaryAction = true
        row.button.preferredMenuElementOrder = .fixed
        row.addSubview(row.button)
        return row
    }

    func updateUIView(_ row: Row, context: Context) {
        let button = row.button
        button.accessibilityLabel = title
        button.accessibilityValue = value
        button.accessibilityIdentifier = identifier
        let menu = UIMenu(children: actions)
        button.menu = menu
        button.contextMenuInteraction?.updateVisibleMenu { _ in menu }
    }
}

struct GeneralSettings: View {
    @ObservedObject var model: Workspace
    @ObservedObject var store: PreferenceStore
    let openPhotos: () -> Void
    @State private var nickname = ""
    @State private var photoCount = 0
    @FocusState private var naming: Bool
    @Environment(\.colorScheme) private var scheme
    private let themes = ["跟随系统", "浅色", "深色"]
    private var options: GeneralOptions { model.general }
    // Share the active model service’s search switch. Demo choices never change a live connection.
    private var search: Binding<Bool> {
        guard model.connection != nil else { return $model.general.demoSearch }
        return Binding(get: { model.connection?.search ?? false }, set: { model.connection?.search = $0 })
    }
    private var divider: some View { Divider().padding(.leading, 20) }

    var body: some View {
        SettingsPage(title: "常规", bottom: 48) {
            VStack(spacing: 32) {
                GeneralGroup(footer: "选择打开 ChatGPT 时的起始页面。") {
                    choice("起始页面", $model.general.start, GeneralOptions.Start.allCases, label: { $0.rawValue })
                }
                GeneralGroup {
                    choice("外观", $model.theme, Array(themes.indices), label: { themes[$0] })
                    divider
                    accentPicker
                }
                GeneralGroup(title: "昵称") {
                    TextField("昵称", text: $nickname).focused($naming).submitLabel(.done)
                        .autocorrectionDisabled().onSubmit { naming = false }
                        .onChange(of: naming) { if !naming { saveName() } }
                        .padding(.horizontal, 20).frame(height: 54).accessibilityIdentifier("generalNickname")
                }
                GeneralGroup {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        GeneralRow(title: "应用语言", value: "中文", arrow: .sdkChevronRight)
                    }
                    divider
                    toggle("自动更正拼写", $model.general.autocorrect)
                }
                GeneralGroup(footer: ReferencePhotos.intro) {
                    Button(action: openPhotos) {
                        GeneralRow(title: "参考照片", value: photoCount == 0 ? "添加" : "\(photoCount) 张",
                                   arrow: .sdkChevronRight)
                    }.accessibilityIdentifier("referencePhotos")
                }
                GeneralGroup { toggle("触觉反馈", $model.general.haptics) }
                GeneralGroup { choice("可视化回答", $model.general.visual, ["默认", "简洁"], label: { $0 }) }
                searchAndIntelligence
                localSettings
            }
        }
        .onAppear {
            nickname = store.value.nickname
            photoCount = ReferencePhotos.count(in: model.referenceDirectory)
        }
        .onDisappear { saveName() }
    }

    private func saveName() {
        let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty, name != store.value.nickname { store.value.nickname = name }
        nickname = store.value.nickname
    }

    private func toggle(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(title, isOn: binding).padding(.leading, 20).padding(.trailing, 14).frame(minHeight: 54)
    }

    private func choice<Value: Hashable>(_ title: String, _ binding: Binding<Value>, _ values: [Value],
                                         label: (Value) -> String) -> some View {
        let value = label(values.contains(binding.wrappedValue) ? binding.wrappedValue : values[0])
        let actions = values.map { item in
            UIAction(title: label(item), state: item == binding.wrappedValue ? .on : .off) { _ in
                binding.wrappedValue = item
            }
        }
        return GeneralRow(title: title, value: value).accessibilityHidden(true)
            .overlay(GeneralMenu(title: title, value: value, actions: actions))
    }

    private var accentPicker: some View {
        let current = model.chatAccent
        let actions = ChatAccent.choices.map { accent in
            UIAction(title: accent.name, image: dot(accent), state: accent == current ? .on : .off) { _ in
                model.chatAccent = accent
            }
        }
        return GeneralRow(title: "强调色", value: current.name, dot: current.swatch).accessibilityHidden(true)
            .overlay(GeneralMenu(title: "强调色", value: current.name, identifier: "chatAccent", actions: actions))
    }

    private func dot(_ accent: ChatAccent) -> UIImage {
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { context in
            context.cgContext.setFillColor(accent.swatch.resolvedColor(with: traits).cgColor)
            context.cgContext.fillEllipse(in: CGRect(x: 3.75, y: 3.75, width: 12.5, height: 12.5))
        }
        return image.withRenderingMode(.alwaysOriginal)
    }

    private var searchAndIntelligence: some View {
        Group {
            GeneralGroup {
                toggle("搜索建议", $model.general.suggestions)
                divider
                toggle("热门趋势搜索", $model.general.trends)
            }
            GeneralGroup {
                toggle("资料空间搜索", $model.general.librarySearch)
                divider
                toggle("网络搜索", search)
            }
            GeneralGroup(footer: "根据对话预测你的下一条消息。按空格键即可接受预测内容。") {
                toggle("显示预测内容", $model.general.predictions)
            }
            GeneralGroup(title: "智能", footer: "当你提出复杂问题时，ChatGPT 可自动切换到更高的智能级别。") {
                reasoningMenu
                divider
                toggle("更高智能级别", $model.general.higherIntelligence)
            }
        }
    }

    private var reasoningMenu: some View {
        let count = options.reasoning.count
        let value = count == 0 ? "使用默认设置" : "已选择 \(count) 项"
        let reset = UIAction(title: "使用默认设置") { _ in model.general.reasoning = Set(GeneralOptions.levels) }
        let levels = GeneralOptions.levels.map { name in
            UIAction(title: name, attributes: .keepsMenuPresented,
                     state: options.reasoning.contains(name) ? .on : .off) { _ in
                model.general.reasoning.formSymmetricDifference([name])
            }
        }
        return GeneralRow(title: "推理选项", value: value).accessibilityHidden(true)
            .overlay(GeneralMenu(title: "推理选项", value: value, actions: [reset] + levels))
    }

    private var localSettings: some View {
        GeneralGroup(title: "小窝") {
            toggle("头像动画", $model.animated)
            divider
            Button { model.order = ToolCard.allCases } label: {
                GeneralRow(title: "恢复默认卡片顺序", arrow: nil)
            }
            if model.pinned != nil {
                divider
                Button { model.pinned = nil } label: { GeneralRow(title: "取消置顶", arrow: nil) }
            }
        }
    }
}
