import SwiftUI

struct PluginGallery: View {
    @ObservedObject var store: PreferenceStore
    @State private var search = ""
    @State private var section = ""
    @State private var loading = true
    @State private var selected: String?
    private var installed: [String] { store.value.installed }
    private let popular = ["Gmail", "Google Drive", "Google Calendar", "GitHub"]
    private let newItems = ["Marketing", "Shop", "Best Buy", "DoorDash"]
    private let business = ["Dropbox", "Intuit QuickBooks", "HubSpot"]
    private let captions = [
        "Gmail": "Read and manage Gmail", "Google Drive": "Drive, Docs, Sheets or Slides",
        "Google Calendar": "Manage Google Calendar events", "GitHub": "Triage PRs, issues, CI, and publish flows",
        "Marketing": "Research markets, plan campaigns and more", "Shop": "Shop millions of stores",
        "Best Buy": "Discovery & suggestions", "DoorDash": "Food ordering at your fingertips",
        "Dropbox": "Find, create, and take action", "Intuit QuickBooks": "See insights on your business",
        "HubSpot": "Review customer activity",
    ]
    private var all: [String] {
        var seen = Set<String>()
        return (popular + newItems + business + LocalPreferences().installed).filter { seen.insert($0).inserted }
    }
    private var results: [String] {
        let group: [String]
        switch section {
        case "已安装": group = installed
        case "热门": group = popular
        case "新品推荐": group = newItems
        case "小型企业": group = business
        default: group = all
        }
        return group.filter {
            search.isEmpty || $0.localizedCaseInsensitiveContains(search)
                || (captions[$0] ?? "").localizedCaseInsensitiveContains(search)
        }
    }
    var body: some View {
        SettingsPage(title: "插件", bottom: 88) {
            VStack(alignment: .leading, spacing: 0) {
                if section.isEmpty && search.isEmpty {
                    heading("已安装")
                    GeometryReader { frame in
                        HStack(spacing: max(2, min(12, (frame.size.width - 288) / 5))) {
                            ForEach(installed.prefix(5), id: \.self) { item in
                                Button {
                                    selected = item
                                } label: {
                                    PluginIcon(name: item)
                                }.accessibilityLabel(item)
                            }
                            if installed.count > 5 {
                                Button("+\(installed.count-5)") { section = "已安装" }
                                    .font(.system(size: 16, weight: .medium)).frame(width: 48, height: 48).background(
                                        .secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }.frame(height: 48).padding(.top, 26)
                    if loading {
                        skeleton
                    } else {
                        group("热门", popular)
                        group("新品推荐", newItems)
                        group("小型企业", business)
                    }
                } else {
                    if !section.isEmpty {
                        Button("查看全部插件") { section = "" }.foregroundStyle(.blue).padding(.bottom, 16)
                    }
                    if results.isEmpty { Text("没有匹配的插件").foregroundStyle(.secondary) }
                    ForEach(results, id: \.self) { row($0) }
                }
            }.padding(.horizontal, 4)
        }
        .overlay(alignment: .bottom) { BottomSearch(placeholder: "搜索插件", query: $search) }
        .task {
            try? await Task.sleep(for: .milliseconds(500)); loading = false
        }
        .confirmationDialog(
            selected ?? "", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
            titleVisibility: .visible
        ) {
            if let item = selected {
                Button(
                    installed.contains(item) ? "从本地移除" : "添加到本地", role: installed.contains(item) ? .destructive : nil
                ) { store.value.togglePlugin(item) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只修改本地插件列表，不连接账号或授予权限。")
        }
    }
    private func heading(_ title: String) -> some View {
        Button {
            section = title
        } label: {
            HStack(spacing: 2) {
                Text(title); Image(uiImage: ChatIcon.chevron)
            }.font(.system(size: 17, weight: .medium)).foregroundStyle(.secondary)
        }
    }
    private func group(_ title: String, _ list: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(title).padding(.top, 36).padding(.bottom, 10)
            ForEach(list, id: \.self) { row($0) }
        }
    }
    private func row(_ item: String) -> some View {
        Button {
            selected = item
        } label: {
            HStack(spacing: 0) {
                PluginIcon(name: item).padding(.trailing, 16)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item).font(.system(size: 17, weight: .medium))
                    Text(captions[item] ?? "本地示例").font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(uiImage: installed.contains(item) ? ChatIcon.ellipsis : ChatIcon.attachment).foregroundStyle(
                    .secondary
                ).frame(width: 40)
            }.frame(height: 80).contentShape(Rectangle())
        }.accessibilityIdentifier("plugin-" + item)
    }
    private var skeleton: some View {
        ForEach(0..<2, id: \.self) { _ in
            Capsule().frame(width: 108, height: 16).padding(.top, 38).padding(.bottom, 10)
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 12).frame(width: 48, height: 48)
                    VStack(alignment: .leading) {
                        Capsule().frame(width: 90, height: 16)
                        Capsule().frame(width: 190, height: 12)
                    }
                }.frame(height: 80)
            }
        }.foregroundStyle(.secondary.opacity(0.12))
    }
}

private struct PluginIcon: View {
    let name: String
    private func art(_ resource: ImageResource, _ size: CGFloat = 36) -> some View {
        Image(resource).resizable().frame(width: size, height: size)
    }
    @ViewBuilder private var logo: some View {
        switch name {
        case "Gmail": art(.prefGmail)
        case "Google Drive": art(.prefDrive)
        case "GitHub": art(.prefGithub, 39)
        case "日出": art(.prefSun, 42)
        case "画板": art(.prefPaint, 40)
        case "财务": art(.cardFinance, 44).hueRotation(.degrees(37))
        case "Google Calendar":
            Text("31").font(.system(size: 16, weight: .bold)).frame(width: 30, height: 30).background(
                Color.blue.gradient, in: RoundedRectangle(cornerRadius: 6))
        case "Marketing": Rectangle().fill(Color.cyan.gradient); Image(systemName: "megaphone.fill").font(.title2)
        case "Shop": Color.indigo; Image(systemName: "s.circle.fill").font(.title)
        case "Best Buy":
            Rectangle().fill(Color.indigo.gradient); Text("BEST\nBUY").font(.system(size: 11, weight: .black))
        case "DoorDash": art(.prefDoor)
        case "Dropbox": Color.blue; art(.prefDropbox, 40)
        case "Intuit QuickBooks": Color.green; Text("qb").font(.title2)
        default: Rectangle().fill(Color.teal.gradient); Text(String(name.prefix(1))).font(.title3)
        }
    }
    var body: some View {
        ZStack {
            Color.white; logo
        }.foregroundStyle(.white)
            .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.black.opacity(0.1))).accessibilityHidden(
                true)
    }
}
