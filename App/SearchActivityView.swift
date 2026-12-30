import SwiftUI
import UIKit

private struct SiteFlow: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? 320, subviews, nil)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = arrange(bounds.width, subviews, bounds.origin)
    }
    private func arrange(_ width: CGFloat, _ items: Subviews, _ origin: CGPoint?) -> CGSize {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for item in items {
            let size = item.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0 && x + size.width > width {
                x = 0
                y += row + 6
                row = 0
            }
            if let origin {
                item.place(at: CGPoint(x: origin.x + x, y: origin.y + y), proposal: ProposedViewSize(size))
            }
            row = max(row, size.height)
            x += size.width + 6
        }
        return CGSize(width: width, height: y + row)
    }
}

struct WebSite: Identifiable {
    let url: URL
    let name: String
    var id: String { name }
    init?(_ raw: String) {
        guard let url = URL(string: raw), ["http", "https"].contains(url.scheme?.lowercased()),
            let host = url.host?.lowercased(), !host.isEmpty, url.user == nil, url.password == nil
        else { return nil }
        self.url = url
        name = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
    private static let marks: [String: UIImage] = {
        guard let file = Bundle.main.url(forResource: "SiteIcons", withExtension: "json"),
            let data = try? Data(contentsOf: file),
            let entries = try? JSONDecoder().decode([String: Data].self, from: data)
        else { return [:] }
        return entries.compactMapValues { UIImage(data: $0) }
    }()
    var mark: UIImage? { Self.marks[name] }
    var color: UIColor {
        let n = name.utf8.reduce(0) { ($0 * 31 + Int($1)) % 360 }
        return UIColor(hue: CGFloat(n) / 360, saturation: 0.72, brightness: 0.74, alpha: 1)
    }
    var iconURL: URL? {
        guard name.range(of: #"^[a-z0-9.-]+\.[a-z]{2,}$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://www.google.com/s2/favicons?sz=32&domain=" + name)
    }
}

private struct SiteMark: View {
    var site: WebSite
    @AppStorage("nest.siteIcons") private var icons = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var ready = false
    var body: some View {
        ZStack {
            Circle().fill(Color(uiColor: site.color))
            Text(site.name.prefix(1).uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            if let image = site.mark {
                Image(uiImage: image).resizable().scaledToFit().background(Color(uiColor: Nest.canvas))
            } else if icons, let url = site.iconURL {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.22))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit().background(Color(uiColor: Nest.canvas))
                    }
                }
            }
        }
        .opacity(ready || reduced ? 1 : 0)
        .frame(width: 19, height: 19)
        .background(Color.secondary.opacity(0.10), in: Circle())
        .clipShape(Circle()).accessibilityHidden(true)
        .onAppear {
            withAnimation(reduced ? nil : .easeOut(duration: 0.22).delay(0.08)) { ready = true }
        }
    }
}

struct SearchActivityView: View {
    let record: SearchRecord
    var resize: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var expanded = false
    @State private var showSites = false
    @State private var showAll = false
    @State private var rotating = 0
    private var live: Bool { record.seconds == nil }
    private var sites: [WebSite] { record.sites.compactMap(WebSite.init) }
    private var visible: Bool { live ? !showSites : showSites }
    private let gray = Color(uiColor: Nest.pair(0x838383, 0x999999))

    private func toggle(_ state: Binding<Bool>) {
        resize()
        withAnimation(reduced ? nil : .easeInOut(duration: 0.24)) { state.wrappedValue.toggle() }
    }
    private func arrow(_ down: Bool) -> some View {
        Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium))
            .rotationEffect(.degrees(down ? 90 : 0)).accessibilityHidden(true)
    }
    @ViewBuilder private func siteRow(_ pages: [WebSite]) -> some View {
        let count = pages.count
        let label = (live ? "正在搜索" : "已搜索") + (count > 0 ? " \(count) 个网站" : "网页")
        VStack(alignment: .leading, spacing: 9) {
            Button {
                toggle($showSites)
            } label: {
                HStack(spacing: 7) {
                    if count > 0 {
                        SiteMark(site: pages[rotating % count]).id(pages[rotating % count].id)
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    } else {
                        Circle().fill(Color.secondary.opacity(0.12)).frame(width: 16, height: 16)
                    }
                    if live { ThinkingLabel(label: label) } else { Text(label) }
                    if count > 0 { arrow(visible) }
                }.frame(minHeight: 26).contentShape(Rectangle())
            }
            .accessibilityIdentifier("searchSites")
            .disabled(count == 0)
            .task(id: count) {
                guard live, !reduced, count > 1 else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(950)) } catch { return }
                    withAnimation(.easeInOut(duration: 0.22)) { rotating = (rotating + 1) % count }
                }
            }
            if visible && count > 0 {
                SiteFlow {
                    ForEach(pages.prefix(showAll ? count : 8)) { site in
                        Link(destination: site.url) {
                            HStack(spacing: 4) {
                                SiteMark(site: site)
                                Text(site.name).lineLimit(1).truncationMode(.middle)
                            }.padding(.leading, 4).padding(.trailing, 9)
                        }.accessibilityLabel(site.name)
                            .frame(height: 27).background(Color.secondary.opacity(0.095), in: Capsule())
                    }
                    if count > 8 {
                        Button {
                            toggle($showAll)
                        } label: {
                            Text(showAll ? "折叠显示" : "再显示 \(count - 8) 个").padding(.horizontal, 9)
                                .frame(height: 27).background(Color.secondary.opacity(0.095), in: Capsule())
                        }.accessibilityIdentifier("moreSites")
                    }
                }.foregroundStyle(Color(uiColor: Nest.muted)).font(.system(size: 12.5))
                    .clipped()
                    .transaction { $0.animation = nil }
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }.clipped().foregroundStyle(gray)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            if let seconds = record.seconds, record.generatingImage == true && record.text.isEmpty {
                Text("生成用时 " + ChatPresentation.elapsedLabel(seconds)).foregroundStyle(gray)
            } else if let seconds = record.seconds {
                Button {
                    toggle($expanded)
                } label: {
                    HStack(spacing: 7) {
                        Text((record.generatingImage == true ? "生成用时 " : "思考了 ") + ChatPresentation.elapsedLabel(seconds))
                        arrow(expanded)
                    }.frame(minHeight: 26).contentShape(Rectangle())
                }.clipped().foregroundStyle(gray).accessibilityIdentifier("searchTime")
            }
            if live || expanded {
                if !record.text.isEmpty {
                    MarkdownBody(record.text, streaming: live).transition(.opacity)
                }
                if record.searching { siteRow(sites) } else if live { ThinkingLabel(label: record.generatingImage == true ? "正在生成图像" : "正在思考") }
                if !live { Divider() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .buttonStyle(.plain).font(.system(size: 17))
        .environment(
            \.openURL, OpenURLAction { url in WebSite(url.absoluteString) == nil ? .discarded : .systemAction })
    }
}
