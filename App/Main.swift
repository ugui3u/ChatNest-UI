import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        let args = ProcessInfo.processInfo.arguments
        let testing = args.contains("-ui-test")
        if testing { window.overrideUserInterfaceStyle = args.contains("-dark") ? .dark : .light }
        let fixture = testing ? (ProcessInfo.processInfo.environment["NEST_FIXTURE"] ?? "") : ""
        let service = MockService(delay: testing ? (args.contains("-slow-first-token") ? 4600 : 900) : 1500)
        let root = ChatController(store: ChatStore(service: service, fixture: fixture))
        #if DEBUG
        if testing && fixture == "drawerScroll" {
            let rows = (1...36).map { n in
                ThreadRecord(title: "旅行笔记 · 第\(n)天", messages: [Message(.user, "今天的行程 \(n)")])
            }
            root.store.replace(with: rows, model: root.store.model)
        }
        if testing && fixture == "projectUI" {
            let names = ["创意写作","旅行笔记","读书会","写作"]
            var rows = [ThreadRecord]()
            for (n,name) in names.enumerated() {
                let id = "fixture-\(n)"
                let instructions = n == 2
                    ? "@" + String(repeating: "按时间顺序整理旅行笔记，先写地点和天气，再写沿途遇到的人。保留作者的口吻，把细节整理成一份单独的清单。",count: 45)
                    : n == 3 ? (1...20).map { section in
                    "第\(section)节 · 校对建议\n按时间顺序整理旅行笔记，先写地点和天气，再写沿途遇到的人。保留作者的口吻，遇到不明确的日期请先提问。每一节用一个具体的场景收尾。"
                }.joined(separator:"\n\n") : ""
                root.workspace.preferences.value.projects = (root.workspace.preferences.value.projects ?? [:]).merging([id:instructions]) { _,p in p }
                var info = ProjectInfo(name:name)
                if n == 0 { info.icon=5; info.color=6; info.pinned=true }
                root.workspace.preferences.value.projectInfo = (root.workspace.preferences.value.projectInfo ?? [:]).merging([id:info]) { _,p in p }
                let when = Date().addingTimeInterval(-Double([6,151,90,90][n])*86400)
                var m = Message(.user,"我想换个开头，写一段冬天的故事。")
                m.sentAt = when
                m.attachment = ChatAttachment(name:["冬日散文集","星图笔记","读书清单.pdf","春天的故事"][n],text:"示例")
                rows.append(ThreadRecord(title:"讨论故事的开头",messages:[m],updatedAt:when,projectKey:n == 3 ? nil : id))
            }
            root.store.replace(with:rows,model:root.store.model)
        }
        if testing && fixture == "生成图像" {
            let data = UIGraphicsImageRenderer(size: CGSize(width: 180, height: 200)).jpegData(withCompressionQuality: 0.8) {
                UIColor.systemBlue.setFill()
                $0.fill(CGRect(x: 0, y: 0, width: 180, height: 200))
            }
            var rows = [Message(.user, "/画图 蓝色卡片")]
            var state = ReplyState()
            state.apply(ReplyEvent(type: "activity", generatingImage: true), to: &rows)
            state.apply(ReplyEvent(type: "image", photo: "data:image/jpeg;base64," + data.base64EncodedString(),
                                   text: "蓝色卡片"), to: &rows)
            let history = ThreadRecord(title: fixture, messages: rows)
            root.store.replace(with: [history], model: root.store.model)
            root.store.select(history.id)
        }
        if testing && (fixture == "时间菜单" || fixture == "长回复菜单") {
            var rows = [Message(.user, "碳化硅是什么？"),
                        Message(.assistant, """
                            碳化硅是一种由硅和碳组成的化合物，化学式是 SiC。

                            在晶体里，每个硅原子周围都有四个碳原子，反过来也一样。

                            这种结构让它既坚硬又耐高温。砂轮和一些电子元件里都能见到它。

                            你也许听过它的另一个名字，金刚砂。
                            """),
                        Message(.user, "这不就又有硅又有碳基吗"), Message(.assistant, "对，里面既有硅，也有碳。")]
            let today = Calendar.current.startOfDay(for: Date())
            let now = fixture == "长回复菜单" ? today.addingTimeInterval(-60) : today.addingTimeInterval(3600 * 12)
            for (i, seconds) in [-3700.0, -3660, -60, 0].enumerated() {
                rows[i].sentAt = now.addingTimeInterval(seconds)
            }
            rows[3].modelID = "gpt-6.3-astra"
            if fixture == "长回复菜单" {
                rows[3].text = Samples.long
            }
            let history = ThreadRecord(title: fixture, messages: rows)
            root.store.replace(with: [history], model: root.store.model)
            root.store.select(history.id)
        }
        if testing && fixture == "表格预览" {
            let text = """
            **周六上午更合适**，可以多留一小时慢慢逛。

            | 地点 | 建议时段 | 停留时间 |
            |:--|:--:|--:|
            | **兰花园** | 09:00–10:30 | 90 分钟 |
            | 湖畔步道 | 10:30–11:00 | 30 分钟 |
            | 咖啡馆 | 11:00–11:45 | 45 分钟 |

            这条路线适合慢慢逛，累了就休息。

            > 记得带水和遮阳帽。
            > 下雨的话可以先去咖啡馆。

            | 日期 | 天气 | 气温 | 风速 | 降雨概率 | 出行建议 |
            | --- | --- | ---: | ---: | ---: | --- |
            | 周六 | 多云 | 27°C | 12 km/h | 10% | 适合散步 |
            | 周日 | 阵雨 | 26°C | 16 km/h | 60% | 带伞 |
            """
            let history = ThreadRecord(title: fixture, messages: [Message(.user,"周末去植物园怎么安排？"),Message(.assistant,text)])
            root.store.replace(with: [history], model: root.store.model)
            root.store.select(history.id)
        }

        if testing && fixture == "长文阅读" {
            let text = (1...18).map { i in
                "第\(i)晚，沿着河岸往前走。远离路灯，找一片视野开阔的草地，给眼睛一点时间适应夜色。先看清北斗七星的轮廓，再顺着斗口找到北极星。"
            }.joined(separator: "\n\n")
            let history = ThreadRecord(title: fixture, messages: [Message(.user, "怎样观星？"), Message(.assistant, text)])
            root.store.replace(with: [history], model: root.store.model)
            root.store.select(history.id)
        }
        if testing && fixture == "分页引用" {
            let rows = (0..<22).flatMap { i in
                [Message(.user, "提问 \(i)"), Message(.assistant, "回答 \(i)")]
            }
            let history = ThreadRecord(title: fixture, messages: rows)
            root.store.replace(with: [history], model: root.store.model)
            root.store.select(history.id)
        }
        #endif
        if !testing {
            window.overrideUserInterfaceStyle = UIUserInterfaceStyle(rawValue: root.workspace.theme) ?? .unspecified
        }
        window.rootViewController = root
        self.window = window
        window.makeKeyAndVisible()
        if !testing {
            root.showTab(root.workspace.initialTab)
            if let (card, project) = root.workspace.previousHub {
                root.openCard(card, initialProject: project)
            } else if root.workspace.general.start == .codex {
                root.openCard(.codex)
            }
        }
        return true
    }
}
