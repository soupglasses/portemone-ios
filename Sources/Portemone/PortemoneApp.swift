// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import SwiftUI
import UserNotifications

@main
struct PortemoneApp: App {
  @UIApplicationDelegateAdaptor private var delegate: AppDelegate
  @Environment(\.scenePhase) private var scenePhase

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(delegate.wallet)
        .environment(delegate.arrivals)
        .tint(.brand)
        .onOpenURL { url in Task { await delegate.wallet.open(url) } }
    }
    .onChange(of: scenePhase) {
      guard scenePhase == .active else { return }
      delegate.start()
      #if DEBUG
        // Demo stores are nearby regardless of where the phone is.
        if DemoWallet.isRequested { return }
      #endif
      Task { await delegate.wallet.becameActive() }
    }
  }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  let arrivals: ArrivalMonitor
  let wallet: WalletModel
  private let store: CardStore
  private var hasStarted = false
  private var unlock: (any NSObjectProtocol)?

  override init() {
    var store = CardStore(file: .applicationSupportDirectory.appending(path: "wallet.json"))
    var defaults = UserDefaults.standard
    #if DEBUG
      if DemoWallet.isDemo {
        store = DemoWallet.store()
        defaults = DemoWallet.defaults()
      }
    #endif
    // A Live Activity launches the app before the first unlock after a restart. Core Location gives
    // up the monitor and session of an app that runs without taking them back, which it cannot yet.
    if !store.isReadable, !UIApplication.shared.isProtectedDataAvailable { exit(0) }
    arrivals = ArrivalMonitor(defaults: defaults, notifier: CardNotifier())
    wallet = WalletModel(store: store, arrivals: arrivals)
    self.store = store
    super.init()
  }

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    Diagnostics.shared.start()
    // Also runs when a geofence launches the app in the background.
    start()
    return true
  }

  /// Does nothing before the first unlock after a restart, when neither settings nor cards can be
  /// read. Becoming available or active then tries again.
  func start() {
    guard !hasStarted else { return }
    guard store.isReadable else {
      unlock =
        unlock
        ?? NotificationCenter.default.addObserver(
          forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil,
          queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.start() } }
      return
    }
    hasStarted = true
    arrivals.restore()
    Task { await CardPush.readTokens() }
    Task { await wallet.fillPushedActivities() }
    Task {
      #if DEBUG
        await DemoWallet.fill(store)
      #endif
      await wallet.load()
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    // The open app shows the card itself, and the Lock Screen has it after that.
    .list
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
  ) async {
    if response.actionIdentifier == UNNotificationDismissActionIdentifier {
      await wallet.loadIfNeeded()
      await arrivals.showNotification(isQuiet: true)
      return
    }
    guard
      let id = response.notification.request.content.userInfo[CardNotifier.cardIDKey] as? String
    else { return }
    await wallet.present(id)
  }
}

extension ShapeStyle where Self == Color {
  /// Readable under white text in both appearances.
  static var brandFill: Color { Color(red: 0.70, green: 0.10, blue: 0.42) }
}

extension Color {
  static let brand = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.48, blue: 0.74, alpha: 1)
        : UIColor(red: 0.70, green: 0.10, blue: 0.42, alpha: 1)
    })
}
