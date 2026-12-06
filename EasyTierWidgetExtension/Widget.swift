import NetworkExtension
import AppIntents
import SwiftUI
import WidgetKit

import EasyTierShared

struct VPNStatusEntry: TimelineEntry {
    let date: Date
    let isConnected: Bool
    let isWebMode: Bool
    let profileName: String
    let ipAddress: String?
    
    init(date: Date, isConnected: Bool, isWebMode: Bool = false, profileName: String, ipAddress: String? = nil) {
        self.date = date
        self.isConnected = isConnected
        self.isWebMode = isWebMode
        self.profileName = profileName
        self.ipAddress = ipAddress
    }
}

struct VPNStatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> VPNStatusEntry {
        VPNStatusEntry(date: Date(), isConnected: false, profileName: "")
    }

    func getSnapshot(in context: Context, completion: @Sendable @escaping (VPNStatusEntry) -> Void) {
        Task {
            let isConnected = await fetchConnectionStatus()
            let options = getOptions()
            let isWebMode = options?.mode == .web
            let profileName = fetchProfileName(options: options)
            completion(VPNStatusEntry(date: Date(), isConnected: isConnected, isWebMode: isWebMode, profileName: profileName, ipAddress: options?.ipv4))
        }
    }

    func getTimeline(in context: Context, completion: @Sendable @escaping (Timeline<VPNStatusEntry>) -> Void) {
        Task {
            let isConnected = await fetchConnectionStatus()
            let options = getOptions()
            let isWebMode = options?.mode == .web
            let profileName = fetchProfileName(options: options)
            let entry = VPNStatusEntry(date: Date(), isConnected: isConnected, isWebMode: isWebMode, profileName: profileName, ipAddress: options?.ipv4)
            let nextRefresh = Date().addingTimeInterval(300)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
    
    func getOptions() -> EasyTierOptions? {
        let defaults = UserDefaults(suiteName: APP_GROUP_ID)
        guard let configData = defaults?.data(forKey: "VPNConfig"),
              let options = try? JSONDecoder().decode(EasyTierOptions.self, from: configData) else {
            return nil
        }
        return options
    }
    
    func getIPv4Address() -> String? {
        return getOptions()?.ipv4?.description
    }

    private func fetchConnectionStatus() async -> Bool {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            guard let manager = resolveTunnelManager(from: managers) else {
                return false
            }
            return [.connecting, .connected, .reasserting].contains(manager.connection.status)
        } catch {
            return false
        }
    }

    private func fetchProfileName(options: EasyTierOptions? = nil) -> String {
        if (options ?? getOptions())?.mode == .web { return NSLocalizedString("web_management.title", comment: "") }
        let defaults = UserDefaults(suiteName: APP_GROUP_ID)
        return defaults?.string(forKey: "selectedProfileName") ?? ""
    }
}

struct VPNStatusWidgetView: View {
    @Environment(\.widgetFamily) var family
    var entry: VPNStatusProvider.Entry
    
    var badgeColor: Color {
        if entry.isConnected {
            .green
        } else {
            .orange
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(badgeColor)
                        .frame(width: 8, height: 8)
                    Text(entry.isConnected ? "vpn_connected" : "vpn_disconnected")
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(badgeColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(badgeColor.opacity(0.1))
                .clipShape(Capsule())
                .layoutPriority(1)
                if family != .systemSmall {
                    Spacer(minLength: 8)
                    Text("EasyTier")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            
            Text(entry.profileName.isEmpty ? "select_network" : LocalizedStringKey(entry.profileName))
                .font(family == .systemSmall ? .title2.bold() : .title.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            if entry.isConnected, !entry.isWebMode {
                Text(entry.ipAddress ?? "DHCP")
                    .font(family == .systemSmall ? .subheadline : .callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            
            Spacer(minLength: 0)

            HStack {
                Spacer(minLength: 0)
                Group {
                    let text: LocalizedStringKey = entry.isConnected ? "vpn_disconnect" : "vpn_connect"
                    if #available(iOS 17.0, macOS 14.0, *) {
                        Button(text, intent: ToggleVPNConnectionIntent())
                    } else {
                        Button(text) {
                            Task {
                                try? await toggleVPNConnection()
                            }
                        }
                    }
                }
                .lineLimit(1)
                .controlSize(family == .systemSmall ? .small : .regular)
                .compatTint(entry.isConnected ? Color.red : Color.accentColor)
                .buttonStyle(.borderedProminent)
                .compatWidgetAccentable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetBackgroundStyle()
    }
}

struct EasyTierStatusWidget: Widget {
    static let kind: String = "\(APP_BUNDLE_ID).widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: VPNStatusProvider()) { entry in
            VPNStatusWidgetView(entry: entry)
        }
        .configurationDisplayName("EasyTier")
        .description("widget_desc")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// Shared VPN toggle logic, usable without App Intents (iOS 15 fallback).
func toggleVPNConnection() async throws {
    let managers = try await NETunnelProviderManager.loadAllFromPreferences()
    guard let manager = resolveTunnelManager(from: managers) else {
        throw TunnelManagerError.unavailable
    }

    let isConnected = [.connecting, .connected, .reasserting].contains(manager.connection.status)
    if isConnected {
        manager.connection.stopVPNTunnel()
    } else {
        try await connectWithManager(manager)
    }

    WidgetCenter.shared.reloadTimelines(ofKind: "\(APP_BUNDLE_ID).widget")
}

@available(iOS 16.0, macOS 13.0, *)
struct ToggleVPNConnectionIntent: AppIntent {
    static let title: LocalizedStringResource = "toggle_vpn"

    func perform() async throws -> some IntentResult {
        try await toggleVPNConnection()
        return .result()
    }
}

extension View {
    @ViewBuilder
    func widgetBackgroundStyle() -> some View {
        if #available(iOS 17.0, macOS 14.0, *) {
            self.containerBackground(.fill.tertiary, for: .widget)
        } else {
            self
        }
    }

    /// `View.tint(_:)` (iOS 16+) with an `accentColor(_:)` fallback on iOS 15.
    @ViewBuilder
    func compatTint(_ color: Color) -> some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            self.tint(color)
        } else {
            self.accentColor(color)
        }
    }

    /// `View.widgetAccentable()` (iOS 16+); no-op on iOS 15.
    @ViewBuilder
    func compatWidgetAccentable(_ isAccentable: Bool = true) -> some View {
        if #available(iOS 16.0, macOS 13.0, *) {
            self.widgetAccentable(isAccentable)
        } else {
            self
        }
    }
}

#if DEBUG
@available(iOS 17.0, macOS 14.0, *)
#Preview(
    "Connected",
    as: .systemSmall,
    widget: {
        EasyTierStatusWidget()
    },
    timeline: {
        VPNStatusEntry(date: Date(), isConnected: true, profileName: "Example")
    }
)

@available(iOS 17.0, macOS 14.0, *)
#Preview(
    "Connected Medium",
    as: .systemMedium,
    widget: {
        EasyTierStatusWidget()
    },
    timeline: {
        VPNStatusEntry(date: Date(), isConnected: true, profileName: "Example")
    }
)

@available(iOS 17.0, macOS 14.0, *)
#Preview(
    "Disconnected",
    as: .systemSmall,
    widget: {
        EasyTierStatusWidget()
    },
    timeline: {
        VPNStatusEntry(date: Date(), isConnected: false, profileName: "Test")
    }
)
#endif
