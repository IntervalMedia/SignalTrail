import Foundation

final class AppEnvironment {
    let store: LocalStoreProviding
    let settingsStore: SettingsStore
    let notificationService: NotificationProviding
    let locationProvider: LocationProviding
    let bluetoothScanner: BluetoothScanner
    let scanCoordinator: ScanCoordinator
    let hunter: HunterController

    init(
        store: LocalStoreProviding? = nil,
        settingsStore: SettingsStore? = nil,
        notificationService: NotificationProviding? = nil,
        locationProvider: LocationProviding? = nil,
        bluetoothScanner: BluetoothScanner? = nil
    ) {
        if let store {
            self.store = store
        } else {
            do {
                self.store = try LocalStore()
            } catch {
                fatalError("Unable to initialise local storage: \(error)")
            }
        }

        self.settingsStore = settingsStore ?? SettingsStore()
        self.notificationService = notificationService ?? NotificationService()
        self.locationProvider = locationProvider ?? CoreLocationProvider()
        self.bluetoothScanner = bluetoothScanner ?? BluetoothScanner()
        scanCoordinator = ScanCoordinator(
            scanner: self.bluetoothScanner,
            locationProvider: self.locationProvider,
            store: self.store,
            settingsStore: self.settingsStore,
            notificationService: self.notificationService
        )
        hunter = HunterController(
            scanner: self.bluetoothScanner,
            settingsStore: self.settingsStore,
            scanCoordinator: scanCoordinator
        )
        scanCoordinator.onWillStart = { [weak hunter] in hunter?.stop() }
        applyAutomaticRetention()
    }

    func applyAutomaticRetention() {
        let days = settingsStore.settings.automaticRetentionDays
        guard days > 0 else { return }
        let cutoff = Date().addingTimeInterval(-TimeInterval(days * 24 * 60 * 60))
        _ = try? store.deleteSessions(olderThan: cutoff)
    }
}
