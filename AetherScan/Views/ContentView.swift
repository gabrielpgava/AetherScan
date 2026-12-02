import AppKit
import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = ScannerViewModel()
    @EnvironmentObject private var updateController: AppUpdateController
    @Environment(\.openWindow) private var openWindow
    @Environment(\.controlActiveState) private var controlActiveState
    @State private var selectedFilter: NetworkFilter = .all
    @State private var sortOrder: [KeyPathComparator<WiFiNetwork>] = []

    private var filteredNetworks: [WiFiNetwork] {
        let networks = viewModel.snapshot?.networks.filter(selectedFilter.includes) ?? []
        return sortOrder.isEmpty ? networks : networks.sorted(using: sortOrder)
    }

    private var snapshotDate: String? {
        viewModel.snapshot?.scannedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var previousScanDate: String? {
        viewModel.status == .ready ? nil : snapshotDate
    }

    private var refreshAction: (() -> Void)? {
        guard viewModel.canRefresh else { return nil }
        return { viewModel.refresh() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            connectionSummary

            VStack(alignment: .leading, spacing: 12) {
                filterBar
                resultsContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            recommendations
            Text(L10n.text("footer.scanLimitations"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(minWidth: 800, minHeight: 540)
        .focusedSceneValue(\.refreshScan, refreshAction)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: viewModel.refresh) {
                    Label(L10n.text("button.refresh"), systemImage: "arrow.clockwise")
                }
                .disabled(!viewModel.canRefresh)
                .help(L10n.text("button.refresh.help"))
            }
        }
        .task {
            viewModel.startIfNeeded()
            updateController.startAutomaticChecks()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            viewModel.refreshAuthorizationStatus()
        }
        .onChange(of: viewModel.status) { announceScanStatus($0) }
    }

    private var header: some View {
        HStack(spacing: 14) {
            appSymbol
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(.blue)
                .frame(width: 42, height: 42)
                .background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("AetherScan")
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                Text(L10n.text("app.subtitle"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            if updateController.hasReadyUpdate {
                Button {
                    openWindow(id: "about")
                } label: {
                    Label(
                        L10n.text("update.badge", updateController.availableVersion ?? ""),
                        systemImage: "arrow.down.circle"
                    )
                }
                .buttonStyle(.bordered)
                .help(L10n.text("update.badge.help"))
            }
        }
    }

    @ViewBuilder
    private var appSymbol: some View {
        if let symbol = NSImage(systemSymbolName: "wifi.badge.plus", accessibilityDescription: "AetherScan") {
            Image(nsImage: symbol)
        } else {
            Image(systemName: "wifi")
        }
    }

    private var connectionSummary: some View {
        HStack(spacing: 14) {
            Image(systemName: connectionSymbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(viewModel.currentConnection == nil ? Color.secondary : Color.blue)
                .frame(width: 40, height: 40)
                .background(.quaternary, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                if let connection = viewModel.currentConnection {
                    Text(L10n.text("connection.connectedTo", connection.displayName))
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    HStack(spacing: 6) {
                        Text(connection.channelText)
                        if let band = connection.band {
                            Text("·")
                            Text(band.title)
                        }
                        if let width = connection.channelWidthMHz {
                            Text("·")
                            Text(L10n.text("format.width", width))
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                } else if viewModel.status.isScanning || viewModel.status == .awaitingPermission {
                    Text(L10n.text("connection.checking"))
                        .font(.headline)
                    Text(L10n.text("connection.waitingForScan"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if viewModel.status == .ready {
                    Text(L10n.text("connection.noActiveReported"))
                        .font(.headline)
                    Text(L10n.text("connection.noActiveNetwork"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(L10n.text("connection.unverified"))
                        .font(.headline)
                    Text(L10n.text("connection.unverifiedDetail"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 12)

            if let rssi = viewModel.currentConnection?.rssi, rssi != 0 {
                SignalIndicator(rssi: rssi)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private var connectionSymbol: String {
        if viewModel.currentConnection != nil { return "wifi" }
        return viewModel.status == .ready ? "wifi.slash" : "wifi.exclamationmark"
    }

    private var filterBar: some View {
        HStack(spacing: 12) {
            Picker(L10n.text("filter.title"), selection: $selectedFilter) {
                ForEach(NetworkFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 620)

            Spacer(minLength: 8)

            if viewModel.snapshot != nil {
                Text(L10n.text("scan.networkCount", filteredNetworks.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.status {
        case .permissionDenied:
            PermissionNotice(
                title: L10n.text("permission.denied.title"),
                message: L10n.text("permission.denied.message"),
                actionTitle: L10n.text("button.openSettings"),
                action: viewModel.openSystemSettings
            )
        case .restricted:
            PermissionNotice(
                title: L10n.text("permission.restricted.title"),
                message: L10n.text("permission.restricted.message"),
                actionTitle: L10n.text("button.openSettings"),
                action: viewModel.openSystemSettings
            )
        case .failed(let message) where viewModel.snapshot == nil:
            ErrorNotice(message: message, retry: viewModel.refresh)
        case .awaitingPermission:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small).accessibilityHidden(true)
                Text(L10n.text("permission.waiting"))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .idle:
            EmptyResults(title: L10n.text("scan.readyToScan"))
        case .scanning, .failed, .ready:
            VStack(alignment: .leading, spacing: 8) {
                scanFeedback
                if !filteredNetworks.isEmpty {
                    networkTable
                } else if previousScanDate != nil {
                    EmptyResults(title: L10n.text("empty.previous"))
                } else if viewModel.status == .ready, selectedFilter == .mine {
                    EmptyResults(
                        title: L10n.text("empty.mine.title"),
                        message: L10n.text("empty.mine.message")
                    )
                } else if viewModel.status == .ready {
                    EmptyResults(
                        title: L10n.text("empty.scan.title"),
                        message: L10n.text("empty.scan.message")
                    )
                } else {
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder
    private var scanFeedback: some View {
        if viewModel.status.isScanning {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small).accessibilityHidden(true)
                Text(L10n.text("scan.searching"))
                    .font(.subheadline)
            }
        } else if case .failed(let message) = viewModel.status {
            HStack(spacing: 12) {
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(L10n.text("button.tryAgain"), action: viewModel.refresh)
            }
        }

        if let previousScanDate {
            Label(L10n.text("scan.previous", previousScanDate), systemImage: "clock.arrow.circlepath")
                .font(.subheadline.weight(.medium))
        } else if let snapshotDate {
            Text(L10n.text("scan.lastUpdated", snapshotDate))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var networkTable: some View {
        Table(filteredNetworks, sortOrder: $sortOrder) {
            TableColumn(L10n.text("table.network")) { network in
                NetworkNameCell(network: network)
            }
            .width(min: 180, ideal: 260, max: 380)

            TableColumn(L10n.text("table.bandChannel"), sortUsing: KeyPathComparator(\WiFiNetwork.channel)) { network in
                VStack(alignment: .leading, spacing: 3) {
                    Text(network.band?.title ?? "—")
                        .font(.body)
                    Text(network.channelText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .width(min: 105, ideal: 130)

            TableColumn(L10n.text("table.frequency")) { network in
                Text(network.frequencyText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 90, ideal: 110)

            TableColumn(L10n.text("table.width")) { network in
                Text(network.widthText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 75, ideal: 90)

            TableColumn(L10n.text("table.signal"), sortUsing: KeyPathComparator(\WiFiNetwork.rssi, order: .reverse)) { network in
                SignalIndicator(rssi: network.rssi)
            }
            .width(min: 100, ideal: 118)

            TableColumn(L10n.text("table.health")) { network in
                HealthBadge(health: ChannelDiagnostics.health(for: network, among: viewModel.snapshot?.networks ?? []))
            }
            .width(min: 150, ideal: 180)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .accessibilityLabel(L10n.text("table.accessibilityLabel"))
    }

    private var recommendations: some View {
        let snapshot = viewModel.snapshot
        return HStack(alignment: .center, spacing: 18) {
            SignalSpectrumArtwork(
                state: snapshot != nil ? .diagnostic : (viewModel.status.isScanning ? .scanning : .empty)
            )
            .frame(width: 54, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text("recommendation.title"))
                    .font(.headline)
                if snapshot != nil {
                    Text(previousScanDate.map { L10n.text("recommendation.previous", $0) }
                        ?? L10n.text("recommendation.subtitle"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            RecommendationItem(
                band: L10n.text("band.2_4"),
                recommendation: snapshot.map { ChannelRecommendation.best2_4GHz(in: $0.networks) },
                scanCompleted: snapshot != nil
            )

            Rectangle()
                .fill(.quaternary)
                .frame(width: 1, height: 38)

            RecommendationItem(
                band: L10n.text("band.5"),
                recommendation: snapshot.flatMap {
                    ChannelRecommendation.best5GHz(in: $0.networks, supportedChannels: $0.supported5GHzChannels)
                },
                scanCompleted: snapshot != nil
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private func announceScanStatus(_ status: ScannerStatus) {
        guard controlActiveState == .key, let window = NSApp.keyWindow else { return }
        let announcement: String
        switch status {
        case .ready: announcement = L10n.text("scan.completed")
        case .failed(let message): announcement = message
        case .permissionDenied: announcement = L10n.text("permission.denied.title")
        case .restricted: announcement = L10n.text("permission.restricted.title")
        case .idle, .awaitingPermission, .scanning: return
        }
        NSAccessibility.post(
            element: window,
            notification: .announcementRequested,
            userInfo: [.announcement: announcement, .priority: NSAccessibilityPriorityLevel.medium.rawValue]
        )
    }
}

private struct NetworkNameCell: View {
    let network: WiFiNetwork

    var body: some View {
        HStack(spacing: 9) {
            if network.isCurrent {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "wifi")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(network.displayName)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if network.isCurrent {
                    if let bssid = network.bssid {
                        Text(bssid)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(L10n.text("network.current"))
                        .font(.caption2.weight(.medium))
                } else if let bssid = network.bssid {
                    Text(bssid)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

private struct SignalIndicator: View {
    let rssi: Int

    private var tint: Color {
        if rssi >= -60 { return .green }
        if rssi >= -75 { return .orange }
        return .red
    }

    var body: some View {
        Label {
            Text(L10n.text("format.rssi", rssi))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.primary)
        } icon: {
            Image(systemName: "wifi")
                .foregroundStyle(tint)
                .accessibilityHidden(true)
        }
        .labelStyle(.titleAndIcon)
    }
}

private struct HealthBadge: View {
    let health: ChannelHealth

    private var tint: Color {
        switch health {
        case .clear: .green
        case .coChannel: .orange
        case .overlap: .red
        case .unavailable: .secondary
        }
    }

    var body: some View {
        Label {
            Text(health.title)
        } icon: {
            Image(systemName: health.symbol)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(tint.opacity(0.11), in: Capsule())
    }
}

private struct RecommendationItem: View {
    let band: String
    let recommendation: ChannelRecommendation?
    let scanCompleted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(band)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let recommendation {
                Text(recommendation.title)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                Text(L10n.text("recommendation.lowestLoad"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("—")
                    .font(.title3.weight(.semibold))
                Text(L10n.text(scanCompleted ? "recommendation.unavailable" : "recommendation.pending"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 112, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct PermissionNotice: View {
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: "location.slash")
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(actionTitle, action: action)
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(28)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ErrorNotice: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 30))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(L10n.text("error.title"))
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(L10n.text("button.tryAgain"), action: retry)
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

private struct EmptyResults: View {
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 10) {
            SignalSpectrumArtwork(state: .empty)
                .frame(width: 132, height: 70)
                .padding(.bottom, 4)
            Text(title)
                .font(.headline)
            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
