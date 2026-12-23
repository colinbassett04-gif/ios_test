import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: scene)
        w.rootViewController = SiteViewController()
        w.makeKeyAndVisible()
        window = w
    }
}

enum Settings {
    static var site: URL? {
        get { UserDefaults.standard.string(forKey: "site").flatMap(SiteRules.normalize) }
        set { UserDefaults.standard.set(newValue?.absoluteString, forKey: "site") }
    }
    /// true: links to other sites do nothing. false: they open in Safari.
    static var blockOutside: Bool {
        get { UserDefaults.standard.bool(forKey: "blockOutside") }
        set { UserDefaults.standard.set(newValue, forKey: "blockOutside") }
    }
}
