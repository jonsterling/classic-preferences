import SwiftUI

private struct AccountProvider: Identifiable {
    let id: String
    let title: String
    let icon: PaneIcon
}

private let providers: [AccountProvider] = [
    .init(id: "icloud", title: "iCloud", icon: .symbol("icloud.fill", .blue)),
    .init(id: "exchange", title: "Microsoft Exchange", icon: .symbol("envelope.fill", .indigo)),
    .init(id: "google", title: "Google", icon: .symbol("g.circle.fill", .red)),
    .init(id: "yahoo", title: "Yahoo!", icon: .symbol("y.circle.fill", .purple)),
    .init(id: "aol", title: "AOL", icon: .symbol("a.circle.fill", .gray)),
    .init(id: "other", title: "Add Other Account…", icon: .symbol("plus", .gray)),
]

struct InternetAccountsPane: View {
    private let paneID = "com.apple.Internet-Accounts-Settings.extension"

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Internet Accounts").font(.system(size: 13, weight: .semibold))
                VStack(spacing: 8) {
                    PaneIconView(icon: .symbol("at", .blue), size: 56)
                    Text("Your accounts can't be listed here").font(.system(size: 12, weight: .medium))
                    NoteText("The list of accounts is stored in a location macOS protects from other apps. Open System Settings to see and edit your accounts.")
                        .multilineTextAlignment(.center)
                    Button("Open Internet Accounts…") { DeepLink.open(paneID) }
                        .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                .searchTarget("internetaccounts.account-list")
            }
            .frame(width: 210)

            VStack(alignment: .leading, spacing: 12) {
                Text("Add an account for Mail, Contacts, Calendar, Messages and other apps in System Settings. Every provider below opens Internet Accounts there, where you pick the provider.")
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(providers) { provider in
                        Button {
                            DeepLink.open(paneID)
                        } label: {
                            HStack(spacing: 12) {
                                PaneIconView(icon: provider.icon, size: 28)
                                Text(provider.title).font(.system(size: 13))
                                Spacer()
                                Image(systemName: "arrow.up.forward.square").foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6).padding(.horizontal, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .modifier(ProviderSearchTarget(providerID: provider.id))
                        if provider.id != providers.last?.id { Divider() }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                Spacer(minLength: 0)
                UnsupportedBanner("Internet accounts can only be added, edited or removed in System Settings. Choosing a provider opens Internet Accounts there.")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ProviderSearchTarget: ViewModifier {
    let providerID: String

    @ViewBuilder
    func body(content: Content) -> some View {
        switch providerID {
        case "icloud": content.searchTarget("internetaccounts.icloud")
        case "exchange": content.searchTarget("internetaccounts.exchange")
        case "google": content.searchTarget("internetaccounts.google")
        case "yahoo": content.searchTarget("internetaccounts.yahoo")
        case "aol": content.searchTarget("internetaccounts.aol")
        case "other": content.searchTarget("internetaccounts.other")
        default: content
        }
    }
}
