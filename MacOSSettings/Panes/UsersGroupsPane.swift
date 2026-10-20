import SwiftUI

// MARK: - Model

private struct UserInfo: Identifiable, @unchecked Sendable {
    var id: String { name }
    let name: String
    let uid: Int
    let fullName: String
    let admin: Bool
    let home: String
    let picture: NSImage?
    let isCurrent: Bool
}

private struct UsersData: @unchecked Sendable {
    var users: [UserInfo] = []
    var guestEnabled = false
    var autoLogin: String?
    var showFullName = false
    var powerButtons = true
    var passwordHints = false
}

private enum UserSelection: Hashable {
    case user(String), guest, loginOptions
}

// MARK: - Loading (read-only)

private enum UsersLoader {
    static let loginWindow = "/Library/Preferences/com.apple.loginwindow"

    static func dscl(_ args: [String]) -> ShellResult { Shell.run("/usr/bin/dscl", [".", "-read"] + args) }

    /// `dscl -read` prints either "Key: value" or "Key:\n value".
    static func value(_ user: String, _ key: String) -> String? {
        let lines = dscl(["/Users/\(user)", key]).lines
        guard let first = lines.first, first.hasPrefix("\(key):") else { return nil }
        let inline = first.dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
        if !inline.isEmpty { return inline }
        return lines.dropFirst().first?.trimmingCharacters(in: .whitespaces)
    }

    static func loginDefault(_ key: String) -> String? {
        let r = Shell.run("/usr/bin/defaults", ["read", loginWindow, key])
        return r.ok ? r.out : nil
    }

    static func loginBool(_ key: String, default value: Bool) -> Bool {
        guard let raw = loginDefault(key)?.lowercased() else { return value }
        return ["1", "true", "yes"].contains(raw)
    }

    static func load() -> UsersData {
        var data = UsersData()
        let admins = Set(dscl(["/Groups/admin", "GroupMembership"]).out
            .replacingOccurrences(of: "GroupMembership:", with: "")
            .split(whereSeparator: { $0.isWhitespace }).map(String.init))
        let current = NSUserName()

        for line in Shell.run("/usr/bin/dscl", [".", "-list", "/Users", "UniqueID"]).lines {
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            guard parts.count == 2, let uid = Int(parts[1]), uid >= 500 else { continue }
            let name = String(parts[0])
            guard !name.hasPrefix("_") else { continue }
            let fullName = value(name, "RealName") ?? name
            let home = value(name, "NFSHomeDirectory") ?? "/Users/\(name)"
            var image: NSImage?
            if let path = value(name, "Picture"), path.hasPrefix("/") { image = NSImage(contentsOfFile: path) }
            data.users.append(UserInfo(name: name, uid: uid, fullName: fullName, admin: admins.contains(name),
                                       home: home, picture: image, isCurrent: name == current))
        }
        data.users.sort { ($0.isCurrent ? 0 : 1, $0.fullName.lowercased()) < ($1.isCurrent ? 0 : 1, $1.fullName.lowercased()) }

        data.guestEnabled = loginBool("GuestEnabled", default: false)
        data.autoLogin = loginDefault("autoLoginUser")
        data.showFullName = loginBool("SHOWFULLNAME", default: false)
        data.powerButtons = !loginBool("PowerOffDisabled", default: false)
        data.passwordHints = (Int(loginDefault("RetriesUntilHint") ?? "0") ?? 0) > 0
        return data
    }
}

// MARK: - Pane

struct UsersGroupsPane: View {
    @State private var data: UsersData?
    @State private var selection: UserSelection?
    @State private var token = 0

    private static let paneID = "com.apple.Users-Groups-Settings.extension"

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 6) {
                list.frame(width: 210)
                HStack(spacing: 4) {
                    Button { DeepLink.open(Self.paneID) } label: { Image(systemName: "plus").frame(width: 20, height: 14) }
                        .help("Adding users is done in System Settings")
                        .searchTarget("users.add-user")
                    Button { DeepLink.open(Self.paneID) } label: { Image(systemName: "minus").frame(width: 20, height: 14) }
                        .help("Deleting users is done in System Settings")
                        .searchTarget("users.delete-user")
                    Spacer()
                }
                .controlSize(.small)
            }
            Group {
                if let data { detail(data) } else { ProgressView().controlSize(.small) }
            }
            .frame(width: 404, alignment: .top)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(height: 400)
        .task(id: token) {
            let loaded = await Task.detached(priority: .userInitiated) { UsersLoader.load() }.value
            data = loaded
            if selection == nil {
                selection = loaded.users.first(where: { $0.isCurrent }).map { .user($0.name) } ?? .loginOptions
            }
        }
    }

    // MARK: List

    private var list: some View {
        List(selection: $selection) {
            if let data {
                if let me = data.users.first(where: { $0.isCurrent }) {
                    Section("Current User") { userRow(me) }
                }
                let others = data.users.filter { !$0.isCurrent }
                if !others.isEmpty {
                    Section("Other Users") { ForEach(others) { userRow($0) } }
                }
                Section {
                    HStack(spacing: 8) {
                        Avatar(image: nil, size: 32, symbol: "person.fill.questionmark")
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Guest User")
                            Text(data.guestEnabled ? "Enabled" : "Off").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    .tag(UserSelection.guest)
                }
                Section {
                    Label("Login Options", systemImage: "house.fill").tag(UserSelection.loginOptions)
                }
            }
        }
        .listStyle(.bordered)
        .prefSection { title in
            switch title {
            case "Guest User": selection = .guest
            case "Login Options": selection = .loginOptions
            default: return false
            }
            return true
        }
    }

    private func userRow(_ user: UserInfo) -> some View {
        HStack(spacing: 8) {
            Avatar(image: user.picture, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(user.fullName).lineLimit(1)
                Text(user.admin ? "Admin" : "Standard").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .tag(UserSelection.user(user.name))
    }

    // MARK: Detail

    @ViewBuilder
    private func detail(_ data: UsersData) -> some View {
        switch selection {
        case .user(let name):
            if let user = data.users.first(where: { $0.name == name }) { userDetail(user) }
        case .guest:
            guestDetail(data)
        case .loginOptions:
            loginOptions(data)
        case nil:
            Text("Select a user").foregroundStyle(.secondary)
        }
    }

    private func userDetail(_ user: UserInfo) -> some View {
        VStack(spacing: 14) {
            Avatar(image: user.picture, size: 96)
            Text(user.fullName).font(.system(size: 18, weight: .semibold))
            Text(user.admin ? "Admin" : "Standard").foregroundStyle(.secondary)
            PrefForm {
                PrefRow("Account name:") { Text(user.name).textSelection(.enabled).foregroundStyle(.secondary) }
                PrefRow("Home folder:") { Text(user.home).lineLimit(1).truncationMode(.middle).textSelection(.enabled).foregroundStyle(.secondary) }
            }
            .searchTarget("users.account-info")
            Toggle("Allow user to administer this computer", isOn: .constant(user.admin))
                .disabled(true)
                .help("Account type can only be changed in System Settings")
                .frame(maxWidth: .infinity, alignment: .leading)
                .searchTarget("users.administer")
            Divider()
            SystemSettingsLink(title: "Password, picture, and account type",
                               paneID: Self.paneID,
                               detail: "These are changed in System Settings. Opens the Users & Groups pane.")
                .searchTarget("users.change-password")
            Spacer(minLength: 0)
        }
    }

    private func guestDetail(_ data: UsersData) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Avatar(image: nil, size: 64, symbol: "person.fill.questionmark")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Guest User").font(.system(size: 18, weight: .semibold))
                    Text("Temporary account").foregroundStyle(.secondary)
                }
            }
            Toggle("Allow guests to log in to this computer", isOn: Binding(
                get: { data.guestEnabled }, set: setGuest))
            NoteText("Guests can use this computer without a password. Files and settings created by a guest are deleted when the guest logs out.")
            Spacer(minLength: 0)
            NoteText("Changing this setting asks for an administrator password.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func loginOptions(_ data: UsersData) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            PrefForm {
                PrefRow("Automatic login:") {
                    Text(data.autoLogin ?? "Off").foregroundStyle(.secondary)
                }
                .searchTarget("users.automatic-login")
                Picker("Display login window as:", selection: Binding(
                    get: { data.showFullName }, set: { write("SHOWFULLNAME", .bool($0)) })) {
                    Text("List of users").tag(false)
                    Text("Name and password").tag(true)
                }
                .pickerStyle(.radioGroup)
                .searchTarget("users.display-login-window-as")
            }
            Divider()
            // Outside the form: the label column leaves too little room for the long checkbox title.
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Show the Sleep, Restart, and Shut Down buttons", isOn: Binding(
                    get: { data.powerButtons }, set: { write("PowerOffDisabled", .bool(!$0)) }))
                    .searchTarget("users.show-power-buttons")
                Toggle("Show password hints", isOn: Binding(
                    get: { data.passwordHints }, set: { write("RetriesUntilHint", .int($0 ? 3 : 0)) }))
                    .searchTarget("users.show-password-hints")
            }
            NoteText("Changes to the login window require an administrator password.")
            Divider()
            SystemSettingsLink(title: "Automatic login and other account options…",
                               paneID: Self.paneID,
                               detail: "Automatic login needs a password stored securely, so it can only be changed in System Settings.")
            Spacer(minLength: 0)
        }
    }

    // MARK: Actions

    private enum DefaultsValue { case bool(Bool), int(Int) }

    private func write(_ key: String, _ value: DefaultsValue) {
        let flags: String
        switch value {
        case .bool(let b): flags = "-bool \(b ? "true" : "false")"
        case .int(let n): flags = "-int \(n)"
        }
        _ = Shell.runAdminReporting("/usr/bin/defaults write \(UsersLoader.loginWindow) \(Shell.quote(key)) \(flags)")
        token += 1
    }

    private func setGuest(_ on: Bool) {
        _ = Shell.runAdminReporting("/usr/sbin/sysadminctl -guestAccount \(on ? "on" : "off")")
        token += 1
    }
}

private struct Avatar: View {
    let image: NSImage?
    let size: CGFloat
    var symbol = "person.crop.circle.fill"

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: symbol).resizable().scaledToFit().foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}
