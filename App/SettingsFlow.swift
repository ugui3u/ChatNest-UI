import SwiftUI
import Combine

enum SettingsRoute: Hashable { case settings, general, referencePhotos, harness, account, customize, behavior, memory, saved, plugins }

struct SettingsFlow: View {
    @ObservedObject var model: Workspace
    let root: SettingsRoute
    @State private var path: [SettingsRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            page(root)
                .navigationDestination(for: SettingsRoute.self) { route in page(route) }
        }
    }
    @ViewBuilder private func page(_ route: SettingsRoute) -> some View {
        let store = model.preferences
        Group {
            switch route {
            case .harness: HarnessSettings(model: model)
            case .settings: NestSettings(model: model, preferences: store) { path.append($0) }
            case .general: GeneralSettings(model: model, store: store) { path.append(.referencePhotos) }
            case .referencePhotos: ReferencePhotos(directory: model.referenceDirectory)
            case .account: AccountSettings(store: store)
            case .customize: PersonalSettings(store: store) { path.append($0) }
            case .behavior: BehaviorSettings(store: store, name: model.name)
            case .memory: MemorySettings(store: store) { path.append(.saved) }
            case .saved: SavedNotes(store: store)
            case .plugins: PluginGallery(store: store)
            }
        }.toolbar(.hidden, for: .navigationBar)
            .background(SettingsBackNavigation())
    }
}

struct SettingsPage<Content: View>: View {
    let title: String
    var subtitle = ""
    var top: CGFloat = 94
    var bottom: CGFloat = 24
    var trailing: AnyView? = nil
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack(alignment: .top) {
            Color(uiColor: Nest.canvas).ignoresSafeArea()
            ScrollView {
                content().frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.top, top).padding(
                    .bottom, bottom)
            }.scrollDismissesKeyboard(.interactively).accessibilityIdentifier("page-" + title)
            ZStack {
                if !title.isEmpty {
                    VStack(spacing: 0) {
                        Text(title).font(.system(size: 17, weight: .semibold))
                        if !subtitle.isEmpty { Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary) }
                    }
                }
                HStack {
                    RoundControl(icon: UIImage(resource: .sdkChevronLeft), title: "返回") { dismiss() }
                        .accessibilityIdentifier("settingsBack")
                    Spacer()
                    trailing
                }
            }.padding(16)
                .background {
                    if !title.isEmpty || top >= 90 {
                        Rectangle().fill(.ultraThinMaterial).overlay(Color(uiColor: Nest.canvas).opacity(0.64))
                            .mask(
                                LinearGradient(
                                    stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 1)],
                                    startPoint: .top, endPoint: .bottom))
                    }
                }
        }
        .font(.system(size: 17)).foregroundStyle(Color(uiColor: Nest.ink)).buttonStyle(.plain)
    }
}

struct PreferencePanel<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0, content: content)
            .background(Color(uiColor: Nest.bar), in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color.primary.opacity(0.105)))
    }
}

struct SettingLine: View {
    let title: String
    var icon: UIImage? = nil
    var detail = ""
    var arrow = true
    var divider = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                if let icon { Image(uiImage: icon).resizable().frame(width: 24, height: 24).padding(.trailing, 12) }
                Text(title)
                Spacer(minLength: 3)
                Text(detail).lineLimit(1).foregroundStyle(detail == "连接" ? Color.blue : Color.secondary)
                if arrow { Image(uiImage: ChatIcon.chevron).foregroundStyle(.secondary).padding(.leading, 4) }
            }.padding(.horizontal, 24).frame(height: 54).contentShape(Rectangle())
        }.accessibilityIdentifier("pref-" + title)
            .overlay(alignment: .bottom) { if divider { Divider().padding(.leading, icon == nil ? 20 : 60) } }
    }
}

struct AccountSettings: View {
    @ObservedObject var store: PreferenceStore
    @State private var editing = false
    @State private var nickname = ""
    @State private var avatar = ""
    @State private var unavailable = false
    var body: some View {
        SettingsPage(title: "", top: 16) {
            VStack(spacing: 0) {
                Button {
                    nickname = store.value.nickname; avatar = store.value.avatar; editing = true
                } label: {
                    VStack(spacing: 8) {
                        Text(store.value.avatar).font(.system(size: 43)).frame(width: 72, height: 72).background(
                            .indigo.opacity(0.15), in: Circle()
                        )
                        .overlay(alignment: .bottomTrailing) {
                            Image(uiImage: ChatIcon.rename).resizable().frame(width: 15, height: 15).frame(
                                width: 26, height: 26
                            ).background(.regularMaterial, in: Circle())
                        }
                        Text(store.value.nickname).fontWeight(.semibold)
                    }
                }.accessibilityLabel("编辑本地资料")
                PreferencePanel {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("电子邮件", image: .sdkEmail)
                        Text("未绑定").foregroundStyle(.secondary)
                    }.padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                    Divider().padding(.leading, 16)
                    SettingLine(title: "电话号码", icon: UIImage(resource: .sdkPhone), detail: "未绑定", arrow: false) {
                        unavailable = true
                    }
                    SettingLine(title: "订阅", icon: UIImage(resource: .sdkPlusSquareAdd), detail: "本地预览", arrow: false) {
                        unavailable = true
                    }
                    SettingLine(title: "恢复购买", icon: UIImage(resource: .sdkArrowRotateCw), arrow: false) {
                        unavailable = true
                    }
                    SettingLine(
                        title: "年龄", icon: UIImage(resource: .sdkUser), detail: "未设置", arrow: false, divider: false
                    ) { unavailable = true }
                }.padding(.top, 30)
                PreferencePanel {
                    SettingLine(title: "添加账户", icon: ChatIcon.attachment, arrow: false, divider: false) {
                        unavailable = true
                    }
                }.padding(.top, 32)
            }.padding(.horizontal, 24)
        }
        .alert("本地预览不连接在线账户。", isPresented: $unavailable) { Button("好", role: .cancel) {} }
        .sheet(isPresented: $editing) {
            NavigationStack {
                Form {
                    TextField("昵称", text: $nickname)
                    Picker("头像", selection: $avatar) {
                        ForEach(["🌙", "🌱", "🐦", "☕️", "🌊"], id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                }.navigationTitle("本地资料").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        Button("保存") {
                            store.value.nickname = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                            store.value.avatar = avatar
                            editing = false
                        }.disabled(
                            nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || nickname.count > 16)
                    }
            }.presentationDetents([.medium])
        }
    }
}

/// Recognize above the vertical scroll views, including drags that begin on a row.
@MainActor
final class PageBackPan: NSObject, UIGestureRecognizerDelegate {
    enum Event { case drag(CGFloat), cancel, finish }
    let events = PassthroughSubject<Event, Never>()
    lazy var gesture: UIPanGestureRecognizer = {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(move))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        return pan
    }()
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var node = touch.view
        while let view = node {
            if view is UITextField || view is UISlider || view is AttachmentMenu || view is EffortPanel { return false }
            if let text = view as? UITextView, text.isEditable || text.selectedRange.length > 0 { return false }
            if let scroll = view as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1 { return false }
            node = view.superview
        }
        return true
    }
    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        let velocity = gesture.velocity(in: gesture.view)
        return velocity.x > abs(velocity.y) * 1.3
    }
    // Only one axis owns the drag. A vertical start fails shouldBegin immediately,
    // while a rightward start keeps the list at its current scroll position.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        guard let host = recognizer.view, let scroll = other.view as? UIScrollView, scroll.isDescendant(of: host) else {
            return false
        }
        return other === scroll.panGestureRecognizer && scroll.contentSize.width <= scroll.bounds.width + 1
    }
    @objc private func move(_ pan: UIPanGestureRecognizer) {
        guard let view = pan.view else { return }
        let dx = pan.translation(in: view).x
        switch pan.state {
        case .began, .changed: events.send(.drag(max(0, dx)))
        case .ended:
            let room = view.bounds.width - pan.location(in: view).x + dx
            let threshold = max(36, min(view.bounds.width * 0.38, room * 0.60))
            let projected = dx + pan.velocity(in: view).x * 0.15
            events.send(dx > 18 && projected >= threshold ? .finish : .cancel)
        default: events.send(.cancel)
        }
    }
}

/// SwiftUI disables the system edge gesture when hiding the navigation bar.
/// Scope it to this sheet and prevent a pop at the root or during a transition.
private struct SettingsBackNavigation: UIViewControllerRepresentable {
    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        private let backPan = PageBackPan()
        private var subscription: AnyCancellable?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let navigationController, let edge = navigationController.interactivePopGestureRecognizer else {
                return
            }
            edge.delegate = self
            edge.isEnabled = navigationController.viewControllers.count > 1
            guard edge.isEnabled, let screen = navigationController.topViewController else { return }
            let pan = backPan.gesture
            screen.view.addGestureRecognizer(pan)
            pan.require(toFail: edge)
            if #available(iOS 26.0, *), let native = navigationController.interactiveContentPopGestureRecognizer {
                pan.require(toFail: native)
            }
            subscription = backPan.events.sink { [weak navigationController, weak screen] event in
                guard case .finish = event, let navigationController, navigationController.topViewController === screen,
                      navigationController.transitionCoordinator == nil else { return }
                navigationController.popViewController(animated: true)
            }
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            subscription = nil
            backPan.gesture.view?.removeGestureRecognizer(backPan.gesture)
        }
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else { return false }
            return navigationController.viewControllers.count > 1 && navigationController.transitionCoordinator == nil
        }
    }
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ uiViewController: Controller, context: Context) {}
}
