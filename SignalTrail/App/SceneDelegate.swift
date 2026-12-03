import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var environment: AppEnvironment?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let environment = AppEnvironment()
        self.environment = environment

        let window = UIWindow(windowScene: windowScene)
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = MainTabBarController(environment: environment)
        window.tintColor = AppTheme.accent
        window.makeKeyAndVisible()
        self.window = window

        if let url = connectionOptions.urlContexts.first?.url {
            route(url)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        route(url)
    }

    private func route(_ url: URL) {
        guard AppRoute.isSessionsURL(url),
              let tabBar = window?.rootViewController as? MainTabBarController else {
            return
        }
        tabBar.openSessions()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        environment?.hunter.stop()
        environment?.scanCoordinator.stop(reason: .enteredBackground)
    }
}
