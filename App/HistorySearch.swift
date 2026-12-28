import SwiftUI

extension ChatController {
    func openHistorySearch(archived: Bool) {
        let catalog = SearchCatalog(threads: store.items, opened: recentSearches, archived: archived)
        let screen = HistorySearch(catalog: catalog, archived: archived) { [weak self] entry in
            guard let self else { return }
            self.recentSearches.removeAll { $0 == entry.id }
            self.recentSearches.insert(entry.id, at: 0)
            self.recentSearches = Array(self.recentSearches.prefix(3))
            if entry.kind == .chats {
                self.showTab(.home)
                self.store.select(entry.id)
                self.history.show(false)
            }
        }
        let host = UIHostingController(rootView: screen)
        host.modalPresentationStyle = .overFullScreen
        host.modalTransitionStyle = .crossDissolve
        present(host, animated: true)
    }
}

private struct HistorySearch: View {
    let catalog: SearchCatalog
    let archived: Bool
    let open: (SearchEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var category = SearchCategory.all
    @State private var pinnedOnly = false
    @State private var preview: SearchEntry?
    @State private var voiceNotice = false
    @Namespace private var highlight
    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var categories: [SearchCategory] { archived ? [.all, .chats] : SearchCategory.allCases }
    private var ease: Animation? { reduceMotion ? nil : .snappy(duration: 0.28) }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(uiColor: Nest.canvas).ignoresSafeArea()
            if term.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(archived ? "已归档" : "最近").font(.system(size: 16, weight: .semibold))
                            .frame(height: 36).padding(.leading, 16)
                        ForEach(catalog.recent) { item in
                            SearchRow(item: item, query: "") { select(item) }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2).padding(.bottom, 90)
                }.scrollDismissesKeyboard(.interactively)
            } else {
                VStack(spacing: 10) {
                    categoryBar.padding(.top, 8)
                    TabView(selection: $category) {
                        ForEach(categories, id: \.self) { kind in
                            SearchResults(
                                catalog: catalog, category: kind, query: term,
                                pinnedOnly: pinnedOnly, select: select
                            )
                            .tag(kind)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
            searchBar
        }
        .foregroundStyle(Color(uiColor: Nest.ink))
        .buttonStyle(.plain)
        .task { focused = true }
        .onChange(of: term) { _, value in
            if value.isEmpty { category = .all; pinnedOnly = false }
        }
        .onChange(of: category) { _, _ in if !term.isEmpty { focused = false } }
        .sheet(item: $preview) { SearchReader(entry: $0) }
        .alert("语音搜索暂未接入", isPresented: $voiceNotice) { Button("好", role: .cancel) {} }
    }

    private func select(_ entry: SearchEntry) {
        focused = false
        if entry.kind == .chats { dismiss() } else { preview = entry }
        open(entry)
    }

    private var categoryBar: some View {
        HStack(spacing: 16) {
            Menu {
                Toggle("仅看置顶聊天", isOn: $pinnedOnly)
            } label: {
                Image(.sdkSettingsSlider).frame(width: 44, height: 44)
                    .foregroundStyle(pinnedOnly ? Color.blue : Color.secondary)
            }.accessibilityLabel("筛选").accessibilityIdentifier("filterSearch")
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.self) { kind in
                            let selected = category == kind
                            Button {
                                focused = false
                                withAnimation(ease) { category = kind }
                            } label: {
                                Text(kind.rawValue).font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                                    .padding(.horizontal, 16).frame(height: 44)
                                    .background {
                                        if selected {
                                            Capsule().fill(Color(uiColor: Nest.pair(0xefefef, 0x292929)))
                                                .matchedGeometryEffect(id: "choice", in: highlight)
                                        }
                                    }.contentShape(Capsule())
                            }.id(kind).accessibilityIdentifier("category-" + kind.rawValue)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }.padding(.trailing, 16)
                }.scrollIndicators(.hidden)
                    .onChange(of: category) { _, kind in
                        withAnimation(ease) { proxy.scrollTo(kind, anchor: .center) }
                    }
            }
        }.padding(.leading, 16)
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                Image(uiImage: ChatIcon.search).frame(width: 46, height: 46)
                TextField("搜索", text: $query)
                    .focused($focused).submitLabel(.search).onSubmit { focused = false }
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .accessibilityIdentifier("historyQuery")
                if query.isEmpty {
                    Button {
                        voiceNotice = true
                    } label: {
                        Image(uiImage: ChatIcon.mic).frame(width: 46, height: 46)
                    }.accessibilityLabel("语音搜索")
                } else {
                    Button {
                        query = ""
                        focused = true
                    } label: {
                        Image(.sdkXCircleFilledCrossedClose).foregroundStyle(.primary.opacity(0.68))
                            .frame(width: 46, height: 46)
                    }.accessibilityLabel("清除搜索")
                }
            }.background(Color(uiColor: Nest.bar).opacity(0.88), in: Capsule()).background(.thinMaterial, in: Capsule())
            Button {
                focused = false; dismiss()
            } label: {
                Image(.sdkXCrossed).resizable().frame(width: 24, height: 24).frame(width: 48, height: 48)
                    .background(Color(uiColor: Nest.bar).opacity(0.88), in: Circle()).background(
                        .thinMaterial, in: Circle())
            }.accessibilityLabel("关闭搜索")
        }
        .shadow(color: .black.opacity(0.10), radius: 19, y: 5)
        .padding(.horizontal, focused ? 12 : 16).padding(.bottom, focused ? 12 : 5)
        .background {
            Rectangle().fill(.thinMaterial).overlay(Color(uiColor: Nest.canvas).opacity(0.73))
                .padding(.top, -32).ignoresSafeArea(edges: .bottom)
                .mask(
                    LinearGradient(colors: [.clear, .black, .black], startPoint: .top, endPoint: .bottom)
                        .padding(.top, -32).ignoresSafeArea(edges: .bottom)
                )
                .allowsHitTesting(false)
        }
    }
}

private struct SearchResults: View {
    let catalog: SearchCatalog
    let category: SearchCategory
    let query: String
    let pinnedOnly: Bool
    let select: (SearchEntry) -> Void
    @State private var loading = true
    private struct Request: Equatable { let query: String; let pinnedOnly: Bool }
    var body: some View {
        let rows = catalog.results(query, category: category, pinnedOnly: pinnedOnly)
        let request = Request(query: query, pinnedOnly: pinnedOnly)
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(rows.prefix(loading ? 2 : rows.count)) { row in
                    SearchRow(item: row, query: query) { select(row) }
                }
                if loading {
                    SearchSkeleton()
                } else if rows.isEmpty {
                    Text("没有匹配的结果").foregroundStyle(.secondary).padding(.top, 48)
                }
            }.padding(.bottom, 92)
        }
        .scrollDismissesKeyboard(.interactively)
        .id(query)
        .task(id: request) {
            loading = true
            do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
            loading = false
        }
    }
}

private struct SearchRow: View {
    let item: SearchEntry
    let query: String
    let tap: () -> Void
    private var icon: UIImage {
        switch item.kind {
        case .images: ChatIcon.photo
        case .documents: ChatIcon.paperclip
        case .pages: UIImage(resource: .sdkFileDocument)
        default: UIImage(resource: .sdkChat)
        }
    }
    private func marked(_ value: String) -> AttributedString {
        var text = AttributedString(value)
        if !query.isEmpty, let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
            text[range].foregroundColor = .primary
            text[range].inlinePresentationIntent = .stronglyEmphasized
        }
        return text
    }
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 16) {
                Image(uiImage: icon).renderingMode(.template)
                    .foregroundStyle(item.kind == .chats ? Color.primary : Color.blue)
                    .frame(width: 40, height: 40)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.13)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(marked(item.title)).font(.system(size: 17))
                    Text(marked(item.preview(for: query))).font(.system(size: 13)).foregroundStyle(.secondary)
                }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.horizontal, 16).frame(height: 60).contentShape(Rectangle())
        }.accessibilityIdentifier("result-" + item.title)
    }
}

private struct SearchSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shifted = false
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { n in
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 10).frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 5) {
                        Capsule().frame(maxWidth: n.isMultiple(of: 2) ? 182 : 226).frame(height: 16)
                        Capsule().frame(maxWidth: n.isMultiple(of: 2) ? 258 : 144).frame(height: 13)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 60)
            }
        }
        .padding(.horizontal, 16)
        .foregroundStyle(Color(uiColor: Nest.pair(0xeaeaec, 0x252526)))
        .mask {
            if reduce {
                Color.black
            } else {
                LinearGradient(
                    colors: [.black, .black.opacity(0.38), .black],
                    startPoint: .init(x: shifted ? 1 : -1, y: 0.2), endPoint: .init(x: shifted ? 2 : 0, y: 0.8)
                )
                .onAppear {
                    withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) { shifted = true }
                }
            }
        }.accessibilityHidden(true)
    }
}

private struct SearchReader: View {
    let entry: SearchEntry
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                if entry.kind == .images {
                    Canvas { ctx, size in
                        let stars = [
                            CGPoint(x: 0.72, y: 0.21), CGPoint(x: 0.34, y: 0.17), CGPoint(x: 0.44, y: 0.48),
                            CGPoint(x: 0.51, y: 0.45), CGPoint(x: 0.58, y: 0.42), CGPoint(x: 0.67, y: 0.84),
                            CGPoint(x: 0.28, y: 0.77),
                        ]
                        for (i, p) in stars.enumerated() {
                            let sizeOfStar: CGFloat = (2...4).contains(i) ? 5 : 8
                            let rect = CGRect(
                                x: p.x * size.width, y: p.y * size.height, width: sizeOfStar, height: sizeOfStar)
                            ctx.fill(Path(ellipseIn: rect), with: .color(i == 1 ? .orange : .white))
                        }
                    }.frame(height: 300).background(
                        Color(red: 0.05, green: 0.08, blue: 0.18), in: RoundedRectangle(cornerRadius: 18)
                    ).padding()
                }
                Text(verbatim: entry.text).textSelection(.enabled).padding()
            }
            .navigationTitle(entry.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
        }
    }
}
