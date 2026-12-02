import CoreLocation
import Combine
import Foundation

enum ScannerStatus: Equatable {
    case idle
    case awaitingPermission
    case scanning
    case ready
    case permissionDenied
    case restricted
    case failed(String)

    var isScanning: Bool {
        if case .scanning = self { return true }
        return false
    }
}

@MainActor
final class ScannerViewModel: ObservableObject {
    @Published private(set) var status: ScannerStatus = .idle
    @Published private(set) var snapshot: ScanSnapshot?

    var currentConnection: CurrentConnection? {
        status == .ready ? snapshot?.currentConnection : nil
    }

    var canRefresh: Bool {
        switch status {
        case .idle, .ready, .failed: true
        case .scanning, .awaitingPermission, .permissionDenied, .restricted: false
        }
    }

    private let permission = LocationPermissionService()
    private let scanner = WiFiScanner()
    private let scanQueue = DispatchQueue(label: "com.aetherscan.scan", qos: .userInitiated)
    private var hasStarted = false
    private var scanID: UUID?

    init() {
        permission.onAuthorizationChange = { [weak self] authorization in
            self?.handleAuthorizationChange(authorization)
        }
    }

    func startIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true
        refresh()
    }

    func refresh() {
        guard canRefresh else { return }
        switch permission.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            performScan()
        case .notDetermined:
            status = .awaitingPermission
            permission.requestWhenInUseAuthorization()
        case .denied:
            invalidateScan(status: .permissionDenied)
        case .restricted:
            invalidateScan(status: .restricted)
        @unknown default:
            invalidateScan(status: .permissionDenied)
        }
    }

    func refreshAuthorizationStatus() {
        permission.refreshStatus()
        handleAuthorizationChange(permission.authorizationStatus)
    }

    func openSystemSettings() {
        permission.openSystemSettings()
    }

    private func handleAuthorizationChange(_ authorization: CLAuthorizationStatus) {
        switch authorization {
        case .authorizedAlways, .authorizedWhenInUse:
            if status == .awaitingPermission || status == .permissionDenied || status == .restricted {
                performScan()
            }
        case .denied:
            invalidateScan(status: .permissionDenied)
        case .restricted:
            invalidateScan(status: .restricted)
        case .notDetermined:
            if status != .awaitingPermission { invalidateScan(status: .idle) }
        @unknown default:
            invalidateScan(status: .permissionDenied)
        }
    }

    private func invalidateScan(status: ScannerStatus) {
        scanID = nil
        if snapshot != nil { snapshot = nil }
        if self.status != status { self.status = status }
    }

    private func performScan() {
        guard !status.isScanning else { return }
        let id = UUID()
        scanID = id
        status = .scanning

        scanQueue.async { [weak self, scanner] in
            do {
                let snapshot = try scanner.scan()
                DispatchQueue.main.async {
                    guard let self, self.scanID == id else { return }
                    self.scanID = nil
                    self.snapshot = snapshot
                    self.status = .ready
                }
            } catch {
                DispatchQueue.main.async {
                    guard let self, self.scanID == id else { return }
                    self.scanID = nil
                    let message: String
                    if case WiFiScannerError.interfaceUnavailable = error {
                        message = L10n.text("error.interfaceUnavailable")
                    } else {
                        message = L10n.text("error.scanFailed")
                    }
                    self.status = .failed(message)
                }
            }
        }
    }
}
