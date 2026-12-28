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
        if !testing {
            window.overrideUserInterfaceStyle = UIUserInterfaceStyle(rawValue: root.workspace.theme) ?? .unspecified
        }
        window.rootViewController = root
        self.window = window
        window.makeKeyAndVisible()
        return true
    }
}
