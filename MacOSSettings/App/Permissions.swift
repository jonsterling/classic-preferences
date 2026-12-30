import AppKit
import ApplicationServices
import CoreBluetooth
import CoreLocation
import Observation

/// Status of the macOS permissions this app uses, for the welcome guide. Reading a status never prompts; each
/// `request…` is only called from a button the user clicked.
@Observable
@MainActor
final class Permissions: NSObject {
    static let shared = Permissions()

    enum State: Equatable {
        case granted, denied, notDetermined
        /// Can't be read without System Events running; checking it may show the system prompt.
        case unknown
    }

    private(set) var bluetooth = State.notDetermined
    private(set) var location = State.notDetermined
    private(set) var automation = State.unknown

    @ObservationIgnored private let locationManager = CLLocationManager()
    @ObservationIgnored private var bluetoothManager: CBCentralManager?

    nonisolated private static let systemEvents = "com.apple.systemevents"

    private override init() {
        super.init()
        locationManager.delegate = self
        refresh()
    }

    func refresh() {
        switch CBManager.authorization {
        case .allowedAlways: bluetooth = .granted
        case .denied, .restricted: bluetooth = .denied
        default: bluetooth = .notDetermined
        }

        switch locationManager.authorizationStatus {
        case .authorizedAlways: location = .granted
        case .denied, .restricted: location = .denied
        default: location = .notDetermined
        }

        let systemEventsRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.systemEvents).isEmpty
        if systemEventsRunning {
            automation = Self.automationState(ask: false) ?? automation
        }
    }

    // MARK: Requests (user-initiated only)

    func requestBluetooth() {
        // Creating a central manager makes macOS ask; the same grant covers IOBluetooth.
        bluetoothManager = CBCentralManager(delegate: self, queue: .main)
    }

    func requestLocation() {
        locationManager.requestWhenInUseAuthorization()
    }

    func requestAutomation() {
        Task.detached(priority: .userInitiated) {
            // The consent prompt needs System Events running; it's started hidden and quits on its own later.
            if NSRunningApplication.runningApplications(withBundleIdentifier: Self.systemEvents).isEmpty,
               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.systemEvents) {
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = false
                configuration.hides = true
                _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
                try? await Task.sleep(for: .seconds(1))
            }
            let state = Self.automationState(ask: true)
            await MainActor.run { if let state { Permissions.shared.automation = state } }
        }
    }

    func openPrivacySettings(_ anchor: String) {
        DeepLink.openPrivacy(anchor)
    }

    /// nil when it can't be determined (System Events not running).
    nonisolated private static func automationState(ask: Bool) -> State? {
        var target = AEAddressDesc()
        let created = systemEvents.withCString {
            AECreateDesc(DescType(typeApplicationBundleID), $0, systemEvents.utf8.count, &target)
        }
        guard created == noErr else { return nil }
        defer { AEDisposeDesc(&target) }
        switch AEDeterminePermissionToAutomateTarget(&target, AEEventClass(typeWildCard), AEEventID(typeWildCard), ask) {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        case OSStatus(errAEEventWouldRequireUserConsent): return .notDetermined
        default: return nil
        }
    }
}

extension Permissions: CLLocationManagerDelegate, CBCentralManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async { self.refresh() }
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        DispatchQueue.main.async { self.refresh() }
    }
}
