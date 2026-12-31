import SwiftUI

struct UsageCost: Decodable, Sendable {
    // USD from the original gateway ledger. Round only when formatting the view.
    var usd: Decimal = 0, ordinary: Decimal = 0, read: Decimal = 0
    var write: Decimal = 0, output: Decimal = 0
    var subscription = 0, unknown = 0, unsplit = 0, assumed = 0

    mutating func add(_ value: UsageCost) {
        usd += value.usd
        ordinary += value.ordinary
        read += value.read
        write += value.write
        output += value.output
        subscription += value.subscription
        unknown += value.unknown
        unsplit += value.unsplit
        assumed += value.assumed
    }
}

struct UsageCall: Decodable, Sendable {
    let id, turn: Int
    let stage: String
    let input, output, cached, write: Int?

    var label: String {
        switch stage {
        case "main": "主回复"
        case "gate": "记忆判断"
        case "search": "记忆检索"
        case "select": "记忆筛选"
        case "index": "记忆索引"
        case "heartbeat": "缓存预热"
        case "compact": "上下文压缩"
        case "codex": "Codex"
        default: stage
        }
    }
}

struct UsageRow: Decodable, Sendable {
    let start: TimeInterval
    let model: String
    let input, output, cached, measured, calls, incomplete: Int
    var call: UsageCall?
    var cost: UsageCost?
    var date: Date { Date(timeIntervalSince1970: start) }
    var isPrimary: Bool { call?.stage == "main" || call?.stage == "codex" }
}

struct UsageTotals {
    var input = 0, output = 0, cached = 0, measured = 0, calls = 0, incomplete = 0
    var cost = UsageCost()
    private(set) var hasInput = false, hasOutput = false
    var tokenText: String { hasInput || hasOutput ? total.formatted() : "—" }
    var hitText: String { rate?.formatted(.percent.precision(.fractionLength(1))) ?? "—" }
    var priceLabel: String { cost.unknown > 0 && priced > 0 ? "已计价部分" : "预估费用" }
    var compactTokens: String {
        guard total >= 100_000 else { return tokenText }
        return (Double(total) / 10_000).formatted(.number.precision(.fractionLength(0...1))) + " 万"
    }
    func price(exact: Bool = false) -> String {
        if priced > 0 { return usageDollars(cost.usd, exact: exact) }
        return calls > 0 && calls == cost.subscription ? "订阅" : "—"
    }
    var priced: Int { calls - cost.subscription - cost.unknown }
    var total: Int { input + output }
    var rate: Double? { measured > 0 ? Double(cached) / Double(measured) : nil }
    // A receipt may span several tool rounds. Only count reply generation, even
    // if a background call uses the same model as the reply.
    static func primaryReply(_ rows: [UsageRow]) -> Self {
        Self(rows.filter(\.isPrimary))
    }

    init(_ rows: [UsageRow]) {
        for row in rows {
            hasInput = hasInput || row.call?.input != nil || row.incomplete < row.calls || row.input > 0
            hasOutput = hasOutput || row.call?.output != nil || row.incomplete < row.calls || row.output > 0
            input += row.input
            output += row.output
            cached += row.cached
            measured += row.measured
            calls += row.calls
            incomplete += row.incomplete
            if let price = row.cost { cost.add(price) }
            else { cost.unknown += row.calls }
        }
    }
}

enum UsagePeriod: String, CaseIterable {
    case today = "今天", week = "近 7 天", month = "近 30 天", all = "全部"

    func start(now: Date, calendar: Calendar) -> Date {
        guard self != .all else { return .distantPast }
        let offset = self == .today ? 0 : self == .week ? -6 : -29
        return calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
    }
}

struct UsageReport {
    struct Bucket: Identifiable {
        let id: String
        let value: UsageTotals
    }
    let totals: UsageTotals
    let models: [Bucket]
    let bars: [Bucket]
    private let groups: [Int: [UsageRow]]
    let rangeLabel: String

    struct Turn: Identifiable {
        let id: Int
        let date: Date
        let totals: UsageTotals
        let calls: [UsageRow]
        var reportedTokens: Int? {
            calls.contains { $0.call?.input != nil || $0.call?.output != nil } ? totals.total : nil
        }
    }

    func turns(at index: Int?, model: String? = nil) -> [Turn] {
        let rows = index.map { groups[$0] ?? [] } ?? groups.values.flatMap { $0 }
        let filtered = rows.filter { model == nil || model == $0.model }
        return Dictionary(grouping: filtered, by: { $0.call?.turn }).compactMap { key, calls -> Turn? in
            guard let key, let date = calls.first?.date else { return nil }
            return Turn(id: key, date: date, totals: UsageTotals(calls),
                        calls: calls.sorted { ($0.call?.id ?? 0) < ($1.call?.id ?? 0) })
        }.sorted { $0.date == $1.date ? $0.id > $1.id : $0.date > $1.date }
    }

    static func groupedByModel(_ records: [UsageRow]) -> [Bucket] {
        Dictionary(grouping: records, by: \.model).map { Bucket(id: $0.key, value: UsageTotals($0.value)) }
            .sorted { $0.value.total == $1.value.total ? $0.id < $1.id : $0.value.total > $1.value.total }
    }
    func details(_ index: Int?) -> (totals: UsageTotals, models: [Bucket]) {
        guard let index, bars.indices.contains(index) else { return (totals, models) }
        return (bars[index].value, Self.groupedByModel(groups[index] ?? []))
    }

    init(rows: [UsageRow], period: UsagePeriod, now: Date = .now, calendar: Calendar = .current) {
        let start = period.start(now: now, calendar: calendar)
        let records = rows.filter { $0.date >= start && $0.date <= now }
        totals = UsageTotals(records)
        models = Self.groupedByModel(records)
        let first = period == .all ? calendar.startOfDay(for: records.map(\.date).min() ?? now) : start
        let days = (calendar.dateComponents([.day], from: first, to: now).day ?? 0) + 1
        let stride = max(1, (days + 29) / 30)
        func dateLabel(_ date: Date) -> String {
            "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
        }
        rangeLabel = days == 1 ? dateLabel(now) : dateLabel(first) + " – " + dateLabel(now)
        let count = period == .today ? 24 : (days + stride - 1) / stride
        let groups = Dictionary(grouping: records) { row in
            if period == .today { return calendar.component(.hour, from: row.date) }
            return (calendar.dateComponents([.day], from: first, to: row.date).day ?? 0) / stride
        }
        self.groups = groups
        bars = (0..<count).map { index in
            let date = calendar.date(byAdding: .day, value: index * stride, to: first)!
            var label = dateLabel(date)
            if period == .today { label = String(format: "%02d:00", index) }
            else if stride > 1 {
                let last = min(now, calendar.date(byAdding: .day, value: stride - 1, to: date)!)
                label += "–" + dateLabel(last)
            }
            return Bucket(id: label, value: UsageTotals(groups[index] ?? []))
        }
    }
}

private func usageDollars(_ value: Decimal, exact: Bool = true) -> String {
    let format = Decimal.FormatStyle.number.locale(Locale(identifier: "en_US"))
    if exact { return "$" + value.formatted(format.precision(.fractionLength(2...10))) }
    if value > 0 && value < 0.0001 { return "<$0.0001" }
    let digits = value == 0 || value >= 1 ? 2 : value >= 0.01 ? 4 : 6
    return "$" + value.formatted(format.precision(.fractionLength(digits)))
}

private func usageModel(_ id: String) -> String {
    switch id {
    case "gpt-6-luna": "GPT-6 Luna"
    case "text-embedding-3-small": "Embedding 3 Small"
    default: ChatPresentation.modelDisplayName(id)
    }
}

private var cacheSymbol: String {
    if #available(iOS 18, *) { return "checkmark.arrow.trianglehead.counterclockwise" }
    return "checkmark.circle"
}

private let usageBackground = Color(uiColor: Nest.pair(0xf6f6f8, 0x101011))
private let usagePanel = Color(uiColor: Nest.pair(0xffffff, 0x1d1d1f))

private extension View {
    func usageCard() -> some View {
        background(usagePanel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    func usagePage(_ title: String) -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(usageBackground.ignoresSafeArea())
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

private struct UsageColumn<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18, content: content)
                .padding(.horizontal, 20).padding(.top, 15).padding(.bottom, 26)
        }
    }
}

private struct UsageLine: View {
    let label: String
    let value: String
    var icon: String? = nil
    var detail: String? = nil
    var link = false
    var first = false

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon).font(.system(size: 18)).frame(width: 24)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.system(size: link ? 16 : 15, weight: detail == nil ? .regular : .medium))
                if let detail { Text(detail).font(.system(size: 13)).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !value.isEmpty {
                Text(value).font(.system(size: link ? 16 : 15, weight: detail == nil ? .regular : .medium))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
                    .foregroundStyle(icon == nil ? .primary : .secondary)
            }
            if link {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary).padding(.leading, -6).accessibilityHidden(true)
            }
        }
        .padding(.vertical, 10).padding(.horizontal, 17)
        .frame(minHeight: detail != nil ? 73 : icon != nil ? 61 : 53)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if !first { Divider().padding(.leading, icon == nil ? 17 : 53) }
        }
    }
}

private func usageLink<Destination: View>(_ label: String, _ value: String = "", icon: String? = nil,
                                          detail: String? = nil, first: Bool = false,
                                          @ViewBuilder destination: () -> Destination) -> some View {
    NavigationLink(destination: destination()) {
        UsageLine(label: label, value: value, icon: icon, detail: detail, link: true, first: first)
    }.buttonStyle(.plain)
}

private func usageHeading(_ title: String, _ note: String = "") -> some View {
    HStack {
        Text(title).font(.system(size: 15, weight: .medium))
        Spacer()
        Text(note).font(.footnote).foregroundStyle(.secondary)
    }.padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 10)
}

private struct UsageReceiptHeader: View {
    let label: String
    let value: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 5) {
            Text(label).foregroundStyle(.secondary)
            Text(value).font(.system(size: value.count > 9 ? 32 : 41, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(subtitle).foregroundStyle(.secondary)
        }.font(.system(size: 14)).frame(maxWidth: .infinity)
            .padding(.vertical, 9).multilineTextAlignment(.center)
    }
}

private struct UsageNotes: View {
    let totals: UsageTotals
    var body: some View {
        let cost = totals.cost
        VStack(alignment: .leading, spacing: 5) {
            if totals.incomplete > 0 { Text("\(totals.incomplete) 次调用的用量不完整，仅汇总已上报的部分。") }
            if cost.subscription > 0 { Text("\(cost.subscription) 次订阅调用只统计用量。") }
            if cost.unknown > 0 { Text("\(cost.unknown) 次调用未计价。") }
            if cost.assumed > 0 { Text("\(cost.assumed) 次缓存写入按 30 分钟估算。") }
        }.font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
    }
}

private struct UsageCosts: View {
    let totals: UsageTotals
    var body: some View {
        let cost = totals.cost
        if cost.unsplit > 0 {
            Text("部分记录只有费用总额，暂无完整分项。").font(.footnote).foregroundStyle(.secondary)
        } else if totals.priced > 0 {
            VStack(spacing: 0) {
                usageHeading("费用构成", "USD")
                VStack(spacing: 0) {
                    UsageLine(label: "普通输入", value: usageDollars(cost.ordinary), first: true)
                    UsageLine(label: "缓存命中", value: usageDollars(cost.read))
                    UsageLine(label: "缓存写入", value: usageDollars(cost.write))
                    UsageLine(label: "输出", value: usageDollars(cost.output))
                }.usageCard()
            }
        }
        UsageNotes(totals: totals)
    }
}

private struct UsageCachePage: View {
    let totals: UsageTotals
    let models: [UsageReport.Bucket]
    let scope: String
    var primary: UsageTotals? = nil
    var body: some View {
        UsageColumn {
            if let primary {
                UsageLine(label: "主模型缓存命中率", value: primary.hitText, first: true).usageCard()
            }
            UsageReceiptHeader(label: primary == nil ? scope : "综合命中率", value: totals.hitText, subtitle: "按已上报缓存数据的输入计算")
            let priced = totals.priced > 0 && totals.cost.unsplit == 0
            VStack(spacing: 0) {
                if let rate = totals.rate {
                    ProgressView(value: rate).padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 4)
                }
                UsageLine(label: "命中 Token", value: totals.measured > 0 ? totals.cached.formatted() : "—", first: true)
                UsageLine(label: "参与统计的输入", value: totals.measured > 0 ? totals.measured.formatted() : "—")
                UsageLine(label: "缓存命中费用", value: priced ? usageDollars(totals.cost.read) : "—")
                UsageLine(label: "缓存写入费用", value: priced ? usageDollars(totals.cost.write) : "—")
            }.usageCard()
            if !models.isEmpty {
                VStack(spacing: 0) {
                    usageHeading("各模型命中率")
                    VStack(spacing: 0) {
                        ForEach(models) { item in
                            UsageLine(label: usageModel(item.id), value: item.value.hitText, first: item.id == models.first?.id)
                        }
                    }.usageCard()
                }
            }
            UsageNotes(totals: totals)
        }.usagePage("缓存命中率")
    }
}

private struct UsageSummaryPage: View {
    let title: String
    let totals: UsageTotals
    let models: [UsageReport.Bucket]
    let scope: String
    var ledger: UsageLedger? = nil

    var body: some View {
        UsageColumn {
            UsageReceiptHeader(label: totals.priceLabel + " · USD", value: totals.price(exact: true),
                               subtitle: "\(scope) · \(totals.calls.formatted()) 次调用")
            VStack(spacing: 0) {
                UsageLine(label: "Token 总量", value: totals.tokenText, first: true)
                UsageLine(label: "输入", value: totals.hasInput ? totals.input.formatted() : "—")
                UsageLine(label: "输出", value: totals.hasOutput ? totals.output.formatted() : "—")
                usageLink("缓存命中率", totals.hitText) {
                    UsageCachePage(totals: totals, models: models, scope: scope)
                }
            }.usageCard()
            UsageCosts(totals: totals)
            if let ledger {
                usageLink("查看调用", "\(totals.calls.formatted()) 次", icon: "list.bullet.rectangle", first: true) {
                    ledger
                }.usageCard()
            }
        }.usagePage(title)
    }
}

private struct UsageCallPage: View {
    let row: UsageRow
    let call: UsageCall
    var body: some View {
        let totals = UsageTotals([row])
        UsageColumn {
            UsageReceiptHeader(label: usageModel(row.model) + " · " + call.label,
                               value: totals.price(exact: true), subtitle: usageStamp(row.date, call.turn))
            VStack(spacing: 0) {
                UsageLine(label: "输入 Token", value: call.input?.formatted() ?? "—", first: true)
                UsageLine(label: "输出 Token", value: call.output?.formatted() ?? "—")
                UsageLine(label: "缓存命中率", value: totals.hitText)
                UsageLine(label: "命中 Token", value: call.cached?.formatted() ?? "—")
                UsageLine(label: "写入 Token", value: call.write?.formatted() ?? "—")
            }.usageCard()
            UsageCosts(totals: totals)
        }.usagePage("单次调用")
    }
}

private func usageDay(_ date: Date) -> String {
    let calendar = Calendar.current
    return "\(calendar.component(.month, from: date))月\(calendar.component(.day, from: date))日"
}

private func usageStamp(_ date: Date, _ turn: Int) -> String {
    usageDay(date) + " " + date.formatted(date: .omitted, time: .standard) + " · #\(turn)"
}

private struct UsageRequestPage: View {
    let records: [UsageRow]
    let scope: String
    var filtered = false
    var isReply = false

    var body: some View {
        let totals = UsageTotals(records)
        let models = UsageReport.groupedByModel(records)
        let label = filtered && totals.cost.unknown == 0 ? "所选模型预估费用" : totals.priceLabel
        let primary = isReply ? UsageTotals.primaryReply(records) : nil
        let ordered = records.sorted { $0.isPrimary && !$1.isPrimary }
        UsageColumn {
            UsageReceiptHeader(label: label + " · USD", value: totals.price(exact: true), subtitle: scope)
            VStack(spacing: 0) {
                usageLink("Token 总量", totals.tokenText, icon: "square.3.layers.3d", first: true) {
                    UsageSummaryPage(title: "用量汇总", totals: totals, models: models, scope: scope)
                }
                usageLink(isReply ? "主模型缓存命中率" : "缓存命中率", (primary ?? totals).hitText, icon: cacheSymbol) {
                    UsageCachePage(totals: totals, models: models, scope: scope, primary: primary)
                }
            }.usageCard()
            VStack(spacing: 0) {
                usageHeading("模型调用", "\(totals.calls) 次")
                VStack(spacing: 0) {
                    ForEach(ordered, id: \.call?.id) { row in
                        if let call = row.call {
                            usageLink(call.label, UsageTotals([row]).price(), detail: usageModel(row.model),
                                      first: ordered.first?.call?.id == call.id) {
                                UsageCallPage(row: row, call: call)
                            }.accessibilityIdentifier("call-\(call.id)")
                        }
                    }
                }.usageCard()
            }
            UsageNotes(totals: totals)
        }.usagePage(isReply ? "本次回复用量" : "请求详情")
    }
}

private struct UsageWindow {
    let period: UsagePeriod
    let selected: Int?
    let now: Date
    let label: String
}

private struct UsageLedger: View {
    let model: Workspace
    let window: UsageWindow
    @State private var filter: String?
    @State private var separate: Bool
    @State private var report: UsageReport?
    @State private var failed = false

    init(model: Workspace, window: UsageWindow, filter: String? = nil) {
        self.model = model
        self.window = window
        _filter = State(initialValue: filter)
        _separate = State(initialValue: filter != nil)
    }

    @MainActor private func load() async {
        failed = false
        guard let client = model.connection else { failed = true; return }
        do {
            let rows = try await client.usage(calls: true)
            guard !Task.isCancelled, client.endpoint == model.connection?.endpoint else { return }
            report = UsageReport(rows: rows, period: window.period, now: window.now)
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    var body: some View {
        Group {
            if let report {
                list(report)
            } else if failed {
                ContentUnavailableView {
                    Label("未能读取调用明细", systemImage: "list.bullet.rectangle")
                } actions: { Button("重新查询") { Task { await load() } } }
            } else {
                ProgressView()
            }
        }
        .usagePage("调用明细")
        .task(id: model.connection?.endpoint) { await load() }
    }

    private func pill(_ text: String) -> some View {
        HStack(spacing: 7) {
            Text(text).lineLimit(1).minimumScaleFactor(0.75)
            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
        }.font(.system(size: 14, weight: .medium)).foregroundStyle(Color.primary)
            .padding(.horizontal, 14).frame(height: 38).background(usagePanel, in: Capsule())
    }

    private func filters(_ report: UsageReport) -> some View {
        HStack {
            Menu {
                Picker("选择模型", selection: $filter) {
                    Text("全部模型").tag(nil as String?)
                    ForEach(report.details(window.selected).models) { item in
                        Text(usageModel(item.id)).tag(Optional(item.id))
                    }
                }
            } label: { pill(filter.map(usageModel) ?? "全部模型") }.accessibilityIdentifier("callModel")
            Spacer()
            Menu {
                Picker("显示方式", selection: $separate) {
                    Text("按请求合并").tag(false)
                    Text("逐次调用").tag(true)
                }
            } label: { pill(separate ? "逐次调用" : "按请求合并") }.accessibilityIdentifier("callGrouping")
        }
    }

    private struct Entry: Identifiable {
        let id: Int
        let date: Date
        let request: UsageReport.Turn?
        let row: UsageRow?
    }

    private func list(_ report: UsageReport) -> some View {
        let turns = report.turns(at: window.selected, model: filter)
        let entries = turns.flatMap { turn -> [Entry] in
            if separate {
                return turn.calls.compactMap { row in
                    guard let call = row.call else { return nil }
                    return Entry(id: call.id, date: turn.date, request: nil, row: row)
                }
            }
            return [Entry(id: turn.id, date: turn.date, request: turn, row: nil)]
        }
        let days = Dictionary(grouping: entries) { Calendar.current.startOfDay(for: $0.date) }
        return ScrollView {
            LazyVStack(spacing: 0) {
                filters(report).padding(.bottom, 15)
                if days.isEmpty { Text("这段时间暂无调用。").foregroundStyle(.secondary).padding(.top, 42) }
                ForEach(days.keys.sorted(by: >), id: \.self) { date in
                    let day = days[date] ?? []
                    usageHeading(usageDay(date),
                                 "\(day.count.formatted()) 次" + (separate ? "调用" : "请求"))
                    ForEach(day) { item in
                        let top: CGFloat = item.id == day.first?.id ? 22 : 0
                        let bottom: CGFloat = item.id == day.last?.id ? 22 : 0
                        entry(item, first: top > 0)
                            .background(usagePanel, in: UnevenRoundedRectangle(topLeadingRadius: top,
                                bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top))
                    }
                    Color.clear.frame(height: 17)
                }
            }.padding(.horizontal, 20).padding(.vertical, 14)
        }.id((filter ?? "") + String(separate))
    }

    @ViewBuilder private func entry(_ item: Entry, first: Bool) -> some View {
        let time = item.date.formatted(date: .omitted, time: .shortened)
        if let turn = item.request, let primary = turn.calls.first(where: \.isPrimary) ?? turn.calls.first {
            let title = primary.call?.stage == "heartbeat" ? "缓存预热" : usageModel(primary.model)
            let price = turn.totals.cost.unknown > 0 && turn.totals.priced > 0 ? "部分计价" : turn.totals.price()
            let tokens = turn.totals.incomplete > 0 ? "用量不完整" : turn.totals.compactTokens + " Token"
            usageLink(title, price, detail: time + " · " + tokens, first: first) {
                UsageRequestPage(records: turn.calls, scope: usageStamp(turn.date, turn.id), filtered: filter != nil)
            }.accessibilityIdentifier("request-\(turn.id)")
        } else if let row = item.row, let call = row.call {
            usageLink(call.label, UsageTotals([row]).price(), detail: time + " · " + usageModel(row.model), first: first) {
                UsageCallPage(row: row, call: call)
            }.accessibilityIdentifier("call-\(call.id)")
        }
    }
}

private struct UsageModelsPage: View {
    let model: Workspace
    let window: UsageWindow
    let totals: UsageTotals
    let models: [UsageReport.Bucket]

    var body: some View {
        let ranked = models.sorted { $0.value.cost.usd > $1.value.cost.usd }
        UsageColumn {
            UsageReceiptHeader(label: window.label + " · " + totals.priceLabel, value: totals.price(),
                               subtitle: "\(totals.calls.formatted()) 次调用")
            VStack(spacing: 0) {
                ForEach(ranked) { item in
                    let detail = item.value.compactTokens + " Token · \(item.value.calls.formatted()) 次"
                    usageLink(usageModel(item.id), item.value.price(), detail: detail, first: item.id == ranked.first?.id) {
                        UsageSummaryPage(title: usageModel(item.id), totals: item.value, models: [item], scope: window.label,
                                         ledger: UsageLedger(model: model, window: window, filter: item.id))
                    }.accessibilityIdentifier("cost-" + item.id)
                }
            }.usageCard()
            UsageNotes(totals: totals)
        }.usagePage("按模型查看")
    }
}

private enum UsageMetric: String, CaseIterable {
    case cost = "预估费用", tokens = "Token 总量"
}

private struct UsageGraph: View {
    let bars: [UsageReport.Bucket]
    let period: UsagePeriod
    let metric: UsageMetric
    let accent: Color
    @Binding var selected: Int?

    private func amount(_ item: UsageReport.Bucket) -> Double {
        metric == .tokens ? Double(item.value.total) : NSDecimalNumber(decimal: item.value.cost.usd).doubleValue
    }

    private func tick(_ n: Double) -> String {
        if metric == .cost {
            if n > 0 && n < 0.001 { return "<$0.001" }
            return "$" + n.formatted(.number.precision(.significantDigits(1...3)))
        }
        if n >= 10_000 { return (n / 10_000).formatted(.number.precision(.fractionLength(0...1))) + "万" }
        if n >= 1000 { return (n / 1000).formatted(.number.precision(.fractionLength(0...1))) + "k" }
        return n.formatted(.number.precision(.fractionLength(0...1)))
    }

    private func label(_ i: Int) -> String {
        if period == .today { return i.isMultiple(of: 6) ? "\(i)时" : "" }
        if bars.count <= 7 { return bars[i].id }
        let interval = max(1, (bars.count + 5) / 6)
        guard i % interval == interval / 2 else { return "" }
        return String(bars[i].id.prefix(while: { $0 != "–" }))
    }

    var body: some View {
        let peak = bars.map(amount).max() ?? 0
        let step = peak > 0 ? pow(10.0, floor(log10(peak))) : 1
        let top = max(1, ceil(peak / step)) * step
        GeometryReader { geometry in
            let width = max(1, geometry.size.width - 40)
            let slot = width / CGFloat(max(1, bars.count))
            let height = geometry.size.height - 25
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { i in
                    let y = CGFloat(i) * height / 2
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: width, y: y))
                    }.stroke(.secondary.opacity(0.22), style: StrokeStyle(lineWidth: 0.65, dash: i < 2 ? [3,3] : []))
                    Text(tick(top * Double(2 - i) / 2))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7).frame(width: 40, alignment: .trailing)
                        .position(x: width + 20, y: y)
                }
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(bars.indices, id: \.self) { i in
                        let value = amount(bars[i])
                        let active = selected == nil || selected == i
                        Button {
                            selected = selected == i ? nil : i
                        } label: {
                            RoundedRectangle(cornerRadius: bars.count > 7 ? 3 : 5)
                                .fill(value == 0 ? Color.secondary.opacity(0.14) : accent.opacity(active ? 1 : 0.2))
                                .frame(width: min(23, slot * (bars.count > 7 ? 0.66 : 0.5)),
                                       height: max(2, height * CGFloat(value / top)))
                                .frame(width: slot, height: height, alignment: .bottom)
                                .contentShape(Rectangle())
                                .overlay(alignment: .bottom) {
                                    Text(label(i)).font(.system(size: 11))
                                        .foregroundStyle(selected == i ? accent : Color.secondary)
                                        .fixedSize().offset(y: 25)
                                }
                        }.buttonStyle(.plain)
                            .accessibilityLabel(bars[i].id)
                            .accessibilityIdentifier("usageBar-\(i)")
                            .accessibilityValue(metric == .cost ? bars[i].value.price() : bars[i].value.tokenText)
                    }
                }
                .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { gesture in
                    guard abs(gesture.translation.width) > abs(gesture.translation.height) else { return }
                    selected = max(0, min(bars.count - 1, Int(gesture.location.x / slot)))
                })
            }
        }.frame(height: 143).padding(.top, 22).padding(.bottom, 3)
    }
}

struct UsageScreen: View {
    @ObservedObject var model: Workspace
    var reply: Message? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var period = UsagePeriod.week
    @State private var metric = UsageMetric.cost
    @State private var rows: [UsageRow]?
    @State private var refreshed: Date?
    @State private var failed = false
    @State private var loading = false
    @State private var selected: Int?
    @State private var showingInfo = false
    private var accent: Color { Color(uiColor: model.chatAccent.send) }

    @MainActor private func refresh() async {
        guard !loading, let client = model.connection else { return }
        loading = true
        defer { loading = false }
        do {
            var result = try await client.usage(receipt: reply?.usageReceipt)
            if let receipt = reply?.usageReceipt, result.isEmpty {
                // The gateway commits the ledger after the last stream chunk.
                try await Task.sleep(for: .milliseconds(650))
                result = try await client.usage(receipt: receipt)
            }
            guard !Task.isCancelled, client.endpoint == model.connection?.endpoint else { return }
            rows = result
            refreshed = .now
            selected = nil
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    var body: some View {
        NavigationStack {
            content
                .usagePage(reply == nil ? "用量与费用" : "本次回复用量")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("关闭用量")
                            .accessibilityIdentifier(reply == nil ? "closeUsage" : "closeReplyUsage")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showingInfo = true } label: { Image(systemName: "info.circle") }
                            .accessibilityLabel("统计说明")
                    }
                }
        }
        .tint(accent)
        .onAppear { if reply == nil { model.rememberHub(.usage) } }
        .onDisappear { if reply == nil { model.rememberHub(nil) } }
        .task(id: model.connection?.endpoint) {
            rows = nil
            failed = false
            if reply == nil || reply?.usageReceipt != nil { await refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if reply == nil { Task { await refresh() } }
        }
        .sheet(isPresented: $showingInfo) {
            NavigationStack {
                UsageColumn {
                    if reply != nil {
                        Text("主模型缓存命中率只统计生成回复的调用。点开可查看包含记忆判断、检索等辅助调用的综合命中率。Token 总量和费用包含全部调用。")
                    } else {
                        Text("一次请求可能包含主回复、记忆检索等多次调用。缓存命中率按已上报缓存信息的输入 Token 加权计算。")
                    }
                    Text("预估费用已计入缓存读写，按网关当时记录的美元估价汇总。订阅调用单列，未计价的调用不计入总额。")
                    if reply == nil {
                        Text("统计范围包括小窝网关的所有客户端，日期按设备本地时间划分。点按或滑动柱形图可查看对应时段。")
                    }
                    if let refreshed { Text("更新于 \(refreshed.formatted())").foregroundStyle(.secondary) }
                    Button("刷新用量") {
                        showingInfo = false
                        Task { await refresh() }
                    }.disabled(loading || model.connection == nil || (reply != nil && reply?.usageReceipt == nil))
                }.font(.subheadline).usagePage("统计说明")
                    .toolbar { Button("完成") { showingInfo = false } }
            }.presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private var content: some View {
        if let reply, reply.usageReceipt == nil {
            ContentUnavailableView("这条回复没有用量记录", systemImage: "chart.bar",
                                   description: Text("这条回复没有关联的计费编号，无法单独查询。"))
        } else if model.connection == nil {
            ContentUnavailableView("连接小窝后查看用量", systemImage: "chart.bar")
        } else if let rows, let refreshed, reply == nil {
            overview(UsageReport(rows: rows, period: period, now: refreshed), now: refreshed)
        } else if let rows, !rows.isEmpty, let reply {
            let primary = rows.first(where: \.isPrimary)
            let name = (primary?.model ?? reply.modelID ?? rows[0].model)
            let date = reply.sentAt ?? rows[0].date
            let label = usageModel(name) + " · " + usageDay(date) + " " + date.formatted(date: .omitted, time: .shortened)
            UsageRequestPage(records: rows, scope: label, isReply: true)
        } else if failed || rows != nil {
            ContentUnavailableView {
                Label(failed ? "未能读取用量" : "暂未查到用量", systemImage: "chart.bar")
            } actions: {
                Button("重新查询") { Task { await refresh() } }
            }
        } else { ProgressView() }
    }

    private func overview(_ report: UsageReport, now: Date) -> some View {
        let index = selected.flatMap { report.bars.indices.contains($0) ? $0 : nil }
        let detail = report.details(index)
        let totals = detail.totals
        let scope = index.map { report.bars[$0].id } ?? period.rawValue
        let window = UsageWindow(period: period, selected: index, now: now, label: scope)
        return UsageColumn {
            Picker("统计时段", selection: $period) {
                ForEach(UsagePeriod.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).onChange(of: period) { selected = nil }
            if failed { Text("刷新失败，当前显示上次的统计。").font(.footnote).foregroundStyle(.secondary) }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Menu {
                        Picker("图表显示", selection: $metric) {
                            ForEach(UsageMetric.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(metric.rawValue).font(.system(size: 15, weight: .medium))
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                        }.foregroundStyle(Color.primary).frame(minHeight: 28)
                    }.accessibilityIdentifier("usageMetric")
                    Spacer()
                    if index != nil {
                        Button { selected = nil } label: {
                            HStack(spacing: 4) { Text(scope); Image(systemName: "xmark.circle.fill") }
                        }.font(.footnote).accessibilityLabel("清除时段选择")
                    } else { Text(report.rangeLabel).font(.footnote).foregroundStyle(.secondary) }
                }
                NavigationLink {
                    UsageSummaryPage(title: "用量汇总", totals: totals, models: detail.models, scope: scope)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(metric == .cost ? totals.price() : totals.tokenText)
                            .font(.system(size: 43, weight: .semibold)).tracking(-1)
                            .lineLimit(1).minimumScaleFactor(0.55)
                            .accessibilityIdentifier(metric == .cost ? "usageCost" : "usageTotal")
                        if metric == .cost && totals.priced > 0 {
                            Text("USD").font(.system(size: 15)).foregroundStyle(.secondary)
                        }
                    }
                }.buttonStyle(.plain)
                UsageGraph(bars: report.bars, period: period, metric: metric, accent: accent, selected: $selected)
            }.padding(19).usageCard()
            if totals.calls > 0 {
                VStack(spacing: 0) {
                    usageLink(metric == .cost ? "Token 总量" : "预估费用",
                              metric == .cost ? totals.compactTokens : totals.price(),
                              icon: metric == .cost ? "square.3.layers.3d" : "dollarsign.circle", first: true) {
                        UsageSummaryPage(title: "用量汇总", totals: totals, models: detail.models, scope: scope)
                    }.accessibilityIdentifier("summaryDetails")
                    usageLink("缓存命中率", totals.hitText, icon: cacheSymbol) {
                        UsageCachePage(totals: totals, models: detail.models, scope: scope)
                    }.accessibilityIdentifier("usageCache")
                }.usageCard()
                VStack(spacing: 0) {
                    usageLink("按模型查看", icon: "square.grid.2x2", first: true) {
                        UsageModelsPage(model: model, window: window, totals: totals, models: detail.models)
                    }.accessibilityIdentifier("usageModels")
                    usageLink("调用明细", totals.calls.formatted() + " 次", icon: "list.bullet.rectangle") {
                        UsageLedger(model: model, window: window)
                    }.accessibilityIdentifier("usageCalls")
                }.usageCard()
            } else {
                Text("这段时间暂无记录").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 36)
            }
        }.refreshable { await refresh() }
    }
}
