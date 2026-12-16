import Foundation
import NetworkExtension

/// Owns the NETunnelProviderManager for the local tunnel and exposes its
/// state to SwiftUI. All published state is mutated on the main actor.
@MainActor
final class TunnelManager: ObservableObject {

    nonisolated static let deviceAddress = "10.7.0.1"
    private nonisolated static let providerBundleIdentifier = "com.manfath.app.tunnel"
    private nonisolated static let localizedDescription = "Manfath"
    /// Pre-1.1.0 configurations used the Arabic name; still match them
    /// so the existing VPN configuration is reused, not duplicated.
    private nonisolated static let legacyLocalizedDescription = "منفذ"

    @Published private(set) var status: NEVPNStatus = .invalid
    @Published private(set) var isConfigured = false
    @Published private(set) var connectedSince: Date?
    @Published private(set) var lastErrorMessage: String?
    @Published private(set) var logLines: [String] = []

    private var manager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?

    init() {
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let connection = notification.object as? NEVPNConnection else { return }
            let newStatus = connection.status
            Task { @MainActor [weak self] in
                self?.applyStatus(newStatus)
            }
        }
        loadExistingConfiguration()
    }

    deinit {
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
        }
    }

    // MARK: - Derived state for the UI

    var statusText: String {
        if !isConfigured && status == .invalid {
            return L10n.text("status.notConfigured")
        }
        switch status {
        case .invalid: return L10n.text("status.notConfigured")
        case .disconnected: return L10n.text("status.disconnected")
        case .connecting: return L10n.text("status.connecting")
        case .connected: return L10n.text("status.connected")
        case .reasserting: return L10n.text("status.reasserting")
        case .disconnecting: return L10n.text("status.disconnecting")
        @unknown default: return L10n.text("status.unknown")
        }
    }

    var isConnected: Bool { status == .connected }

    var isBusy: Bool {
        status == .connecting || status == .disconnecting || status == .reasserting
    }

    // MARK: - Actions

    func toggle() {
        if isConnected || status == .connecting || status == .reasserting {
            stop()
        } else {
            start()
        }
    }

    func start() {
        lastErrorMessage = nil
        ensureManager { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .failure(let error):
                    self.report(error, message: L10n.text("error.prepareConfig"))
                case .success(let manager):
                    do {
                        try manager.connection.startVPNTunnel()
                        self.appendLog(L10n.text("log.startRequested"))
                    } catch {
                        self.report(error, message: L10n.text("error.startTunnel"))
                    }
                }
            }
        }
    }

    func stop() {
        manager?.connection.stopVPNTunnel()
        appendLog(L10n.text("log.stopRequested"))
    }

    // MARK: - Configuration

    private func loadExistingConfiguration() {
        NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error {
                    self.appendLog(L10n.format("log.readConfigFailed", error.localizedDescription))
                    return
                }
                if let existing = Self.findOurManager(in: managers ?? []) {
                    self.manager = existing
                    self.isConfigured = true
                    self.applyStatus(existing.connection.status)
                    self.appendLog(L10n.text("log.foundConfig"))
                } else {
                    self.appendLog(L10n.text("log.noConfigYet"))
                }
            }
        }
    }

    private func ensureManager(completion: @escaping (Result<NETunnelProviderManager, Error>) -> Void) {
        NETunnelProviderManager.loadAllFromPreferences { [weak self] managers, error in
            if let error {
                completion(.failure(error))
                return
            }
            let manager = Self.findOurManager(in: managers ?? []) ?? NETunnelProviderManager()

            let proto = NETunnelProviderProtocol()
            proto.providerBundleIdentifier = Self.providerBundleIdentifier
            proto.serverAddress = Self.deviceAddress
            manager.protocolConfiguration = proto
            manager.localizedDescription = Self.localizedDescription
            manager.isEnabled = true

            manager.saveToPreferences { saveError in
                if let saveError {
                    completion(.failure(saveError))
                    return
                }
                // After saving, the configuration must be reloaded before use.
                manager.loadFromPreferences { loadError in
                    if let loadError {
                        completion(.failure(loadError))
                        return
                    }
                    Task { @MainActor [weak self] in
                        self?.manager = manager
                        self?.isConfigured = true
                        self?.appendLog(L10n.text("log.configSaved"))
                    }
                    completion(.success(manager))
                }
            }
        }
    }

    private nonisolated static func findOurManager(in managers: [NETunnelProviderManager]) -> NETunnelProviderManager? {
        managers.first { manager in
            let proto = manager.protocolConfiguration as? NETunnelProviderProtocol
            return proto?.providerBundleIdentifier == providerBundleIdentifier
                || manager.localizedDescription == localizedDescription
                || manager.localizedDescription == legacyLocalizedDescription
        }
    }

    // MARK: - Status and logging

    private func applyStatus(_ newStatus: NEVPNStatus) {
        let previous = status
        status = newStatus
        if newStatus == .connected {
            if connectedSince == nil {
                connectedSince = Date()
            }
        } else if newStatus == .disconnected || newStatus == .invalid {
            connectedSince = nil
        }
        if previous != newStatus {
            appendLog(L10n.format("log.statusChanged", statusText))
        }
    }

    private func report(_ error: Error, message: String) {
        lastErrorMessage = message
        appendLog("\(message) [\(error.localizedDescription)]")
    }

    func appendLog(_ message: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        logLines.append("\(formatter.string(from: Date()))  \(message)")
        if logLines.count > 100 {
            logLines.removeFirst(logLines.count - 100)
        }
    }
}
