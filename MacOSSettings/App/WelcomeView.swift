import SwiftUI

/// First-launch guide: what the app does, the permissions it can use (all optional, requested only on click), and
/// the app's own shortcuts. Shown once; reopen it from Help › Welcome Guide.
struct WelcomeView: View {
    enum Page: Int, CaseIterable {
        case intro, permissions, shortcuts
    }

    var dismiss: () -> Void = {}
    @State var page: Page = .intro

    static let shownKey = "WelcomeGuideShown"

    /// First launch, not when rendering snapshots or running tests.
    static var shouldShowAtLaunch: Bool {
        !UserDefaults.standard.bool(forKey: shownKey)
            && UserDefaults.standard.string(forKey: "snapshot") == nil
            && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case .intro: IntroPage()
                case .permissions: PermissionsPage()
                case .shortcuts: ShortcutsPage()
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.horizontal, 28)
            .padding(.top, 24)
            .padding(.bottom, 16)

            Divider()

            HStack {
                HStack(spacing: 6) {
                    ForEach(Page.allCases, id: \.self) { item in
                        Circle()
                            .fill(item == page ? Color.accentColor : Color.secondary.opacity(0.35))
                            .frame(width: 7, height: 7)
                    }
                }
                Spacer()
                if page != .intro {
                    Button("Back") { go(-1) }
                }
                if page == .shortcuts {
                    Button("Get Started") { finish() }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue") { go(1) }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 600)
    }

    private func go(_ offset: Int) {
        if let next = Page(rawValue: page.rawValue + offset) { page = next }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: Self.shownKey)
        dismiss()
    }
}

// MARK: - Pages

private struct IntroPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                // The compiled Icon Composer icon; `applicationIconImage` can still be the generic one at this point.
                Image(nsImage: Bundle.main.image(forResource: "icon") ?? NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to Preferences (Classic)")
                        .font(.system(size: 20, weight: .semibold))
                    Text("The familiar System Preferences window, for today's macOS.")
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                Feature(symbol: "square.grid.4x3.fill",
                        title: "The classic layout",
                        text: "Every pane in one icon grid, with tabs where the old System Preferences had them.")
                Feature(symbol: "switch.2",
                        title: "Changes apply directly",
                        text: "Most settings take effect right away. Where macOS only allows a change in System Settings, a button takes you straight there.")
                Feature(symbol: "magnifyingglass",
                        title: "Search that understands you",
                        text: "Type what you want, like “screen too yellow”. With Apple Intelligence you can also ask full questions.")
                Feature(symbol: "bookmark",
                        title: "Bookmarks",
                        text: "Right-click a pane icon or setting to bookmark it. Bookmarks are in the toolbar and rank higher in search.")
                Feature(symbol: "lock",
                        title: "Your password, only when needed",
                        text: "Some system-wide settings need an administrator password. macOS remembers it for a few minutes.")
            }
        }
    }
}

private struct Feature: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct PermissionsPage: View {
    private var permissions: Permissions { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Permissions").font(.system(size: 20, weight: .semibold))
                Text("All of these are optional. You can allow them now, or later when you first use the feature. Everything else works without them.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                PermissionRow(icon: .uti("bluetooth"), title: "Bluetooth",
                              text: "Show your Bluetooth devices and connect or disconnect them.",
                              state: permissions.bluetooth,
                              request: permissions.requestBluetooth,
                              privacyAnchor: "Privacy_Bluetooth")
                Divider().padding(.leading, 48)
                PermissionRow(icon: .uti("location"), title: "Location",
                              text: "Show the name of your Wi-Fi network in Network. macOS treats network names as location data.",
                              state: permissions.location,
                              request: permissions.requestLocation,
                              privacyAnchor: "Privacy_LocationServices")
                Divider().padding(.leading, 48)
                PermissionRow(icon: .uti("automation"), title: "Automation of System Events",
                              text: "Restart after choosing a startup disk, and a fallback for switching between Light and Dark.",
                              state: permissions.automation,
                              request: permissions.requestAutomation,
                              privacyAnchor: "Privacy_Automation")
            }
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))

            NoteText("Privacy permissions for other apps (camera, microphone, …) can only be managed in System Settings; the Security & Privacy pane links there.")
        }
        // Statuses change in System Settings or a system prompt; keep them current while this page is open.
        .task {
            while !Task.isCancelled {
                permissions.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct PermissionRow: View {
    let icon: PaneIcon
    let title: String
    let text: String
    let state: Permissions.State
    let request: () -> Void
    let privacyAnchor: String

    var body: some View {
        HStack(spacing: 12) {
            PaneIconView(icon: icon, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(text).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            switch state {
            case .granted:
                StatusDot(true, "Allowed")
            case .notDetermined:
                Button("Allow…", action: request)
            case .unknown:
                Button("Check…", action: request)
            case .denied:
                VStack(alignment: .trailing, spacing: 3) {
                    StatusDot(false, "Not allowed")
                    Button("Open Settings…") { DeepLink.openPrivacy(privacyAnchor) }
                        .controlSize(.small)
                }
            }
        }
        .padding(.vertical, 10)
    }
}

private struct ShortcutsPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Shortcuts & Startup").font(.system(size: 20, weight: .semibold))
                Text("Optional. You can change these any time in Settings (⌘,).")
                    .foregroundStyle(.secondary)
            }
            AppSettingsForm()
        }
    }
}
