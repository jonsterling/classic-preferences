import SwiftUI

private struct ICloudService: Identifiable {
    let id: String
    let title: String
    let icon: PaneIcon
    /// Keys that may appear as `Name` in MobileMeAccounts' `Services` array.
    let keys: [String]
}

private func appIcon(_ bundleID: String, fallback: PaneIcon) -> PaneIcon {
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) { return .app(url.path) }
    return fallback
}

private struct ICloudAccount {
    var signedIn = false
    var name: String?
    /// Service key -> enabled, for whatever MobileMeAccounts exposes.
    var services: [String: Bool] = [:]
}

private func readICloudAccount() -> ICloudAccount {
    var account = ICloudAccount()
    account.signedIn = FileManager.default.ubiquityIdentityToken != nil
    // MobileMeAccounts is undocumented and is empty on many systems; read defensively.
    if let accounts = Prefs.value("Accounts", domain: "MobileMeAccounts") as? [[String: Any]], let first = accounts.first {
        account.name = (first["DisplayName"] as? String) ?? (first["AccountDescription"] as? String)
        if !account.signedIn { account.signedIn = true }
        for service in first["Services"] as? [[String: Any]] ?? [] {
            if let name = service["Name"] as? String, let enabled = service["Enabled"] as? NSNumber {
                account.services[name] = enabled.boolValue
            }
        }
    }
    return account
}

struct ICloudPane: View {
    @State private var account = ICloudAccount()

    private let services: [ICloudService] = [
        .init(id: "drive", title: "iCloud Drive", icon: .symbol("icloud.fill", .blue), keys: ["DOCUMENT_STORAGE", "CLOUDDESKTOP"]),
        .init(id: "photos", title: "Photos", icon: appIcon("com.apple.Photos", fallback: .symbol("photo.fill", .pink)), keys: ["PHOTOS", "PHOTO_STREAM"]),
        .init(id: "passwords", title: "Passwords & Keychain", icon: .uti("passwords"), keys: ["KEYCHAIN_SYNC"]),
        .init(id: "mail", title: "Mail", icon: appIcon("com.apple.mail", fallback: .symbol("envelope.fill", .blue)), keys: ["MAIL_AND_NOTES", "MAIL"]),
        .init(id: "contacts", title: "Contacts", icon: appIcon("com.apple.AddressBook", fallback: .symbol("person.crop.circle.fill", .brown)), keys: ["CONTACTS"]),
        .init(id: "calendars", title: "Calendars", icon: appIcon("com.apple.iCal", fallback: .symbol("calendar", .red)), keys: ["CALENDAR"]),
        .init(id: "reminders", title: "Reminders", icon: appIcon("com.apple.reminders", fallback: .symbol("checklist", .orange)), keys: ["REMINDERS"]),
        .init(id: "notes", title: "Notes", icon: appIcon("com.apple.Notes", fallback: .symbol("note.text", .yellow)), keys: ["NOTES", "MAIL_AND_NOTES"]),
        .init(id: "safari", title: "Safari", icon: appIcon("com.apple.Safari", fallback: .symbol("safari.fill", .blue)), keys: ["BOOKMARKS"]),
        .init(id: "findmy", title: "Find My Mac", icon: appIcon("com.apple.findmy", fallback: .symbol("location.circle.fill", .green)), keys: ["FIND_MY_MAC", "FMM"]),
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 10) {
                PaneIconView(icon: .symbol("icloud.fill", .blue), size: 80)
                Text(account.signedIn ? (account.name ?? "Signed in to iCloud") : "Status unavailable")
                    .font(.system(size: 14, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .searchTarget("icloud.account-status")
                NoteText(account.signedIn ? "Your Apple Account is signed in on this Mac." : "This Mac can't tell whether you are signed in to iCloud. Open System Settings to check your Apple Account.")
                    .multilineTextAlignment(.center)
                Button("Account Details…") { DeepLink.open("com.apple.systempreferences.AppleIDSettings") }
                    .padding(.top, 6)
                    .searchTarget("icloud.account-details")
                Button("Manage…") { DeepLink.open("com.apple.systempreferences.AppleIDSettings", anchor: "icloud") }
                    .searchTarget("icloud.manage")
            }
            .frame(width: 180)

            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 0) {
                    ForEach(services) { service in
                        HStack(spacing: 10) {
                            PaneIconView(icon: service.icon, size: 24)
                            Text(service.title)
                            Spacer()
                            statusLabel(for: service)
                        }
                        .padding(.vertical, 3).padding(.horizontal, 10)
                        .modifier(ServiceSearchTarget(serviceID: service.id))
                        if service.id != services.last?.id { Divider() }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                UnsupportedBanner("Apple only allows iCloud settings to be changed in System Settings, so this pane shows the status of services but can't turn them on or off. Use Manage… to continue there.")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { account = readICloudAccount() }
    }

    @ViewBuilder
    private func statusLabel(for service: ICloudService) -> some View {
        if let enabled = service.keys.compactMap({ account.services[$0] }).first {
            StatusDot(enabled, enabled ? "On" : "Off").font(.system(size: 11)).foregroundStyle(.secondary)
        } else {
            Text("—").font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}

private struct ServiceSearchTarget: ViewModifier {
    let serviceID: String

    @ViewBuilder
    func body(content: Content) -> some View {
        switch serviceID {
        case "drive": content.searchTarget("icloud.drive")
        case "photos": content.searchTarget("icloud.photos")
        case "passwords": content.searchTarget("icloud.passwords-keychain")
        case "mail": content.searchTarget("icloud.mail")
        case "contacts": content.searchTarget("icloud.contacts")
        case "calendars": content.searchTarget("icloud.calendars")
        case "reminders": content.searchTarget("icloud.reminders")
        case "notes": content.searchTarget("icloud.notes")
        case "safari": content.searchTarget("icloud.safari")
        case "findmy": content.searchTarget("icloud.find-my-mac")
        default: content
        }
    }
}
