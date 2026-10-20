import SwiftUI
import ServiceManagement

/// Settings… (⌘,) for the app itself.
struct AppSettingsView: View {
    var body: some View {
        AppSettingsForm()
            .padding(20)
            .frame(width: 520)
    }
}

/// The app's options, also shown on the last page of the welcome guide.
struct AppSettingsForm: View {
    private var settings: AppSettings { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PrefForm {
                PrefRow("Open this app:") {
                    ShortcutRecorder()
                }
                NoteText("A shortcut that brings System Preferences Classic to the front from any app.")

                Divider()

                PrefRow("⌥ + media keys:") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Open the pane here instead of in System Settings", isOn: Binding(
                            get: { settings.takesOverOptionMediaKeys },
                            set: { settings.setTakesOverOptionMediaKeys($0) }))
                        NoteText("⌥ + brightness opens Displays, ⌥ + volume opens Sound and ⌥ + keyboard brightness opens Keyboard.")
                        if settings.takesOverOptionMediaKeys {
                            mediaKeyStatus
                        }
                    }
                }

                Divider()

                PrefRow("Startup:") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Open at login", isOn: Binding(
                            get: { settings.launchAtLoginStatus == .enabled || settings.launchAtLoginStatus == .requiresApproval },
                            set: { settings.setLaunchAtLogin($0) }))
                        if settings.launchAtLoginStatus == .requiresApproval {
                            HStack {
                                NoteText("Allow it in System Settings › General › Login Items.")
                                Button("Open…") { SMAppService.openSystemSettingsLoginItems() }.controlSize(.small)
                            }
                        }
                    }
                }
            }

            if settings.keepsRunningInBackground {
                NoteText("While a shortcut is on, the app keeps running after you close its window.")
            }
        }
        .onAppear { settings.refreshLaunchAtLogin() }
        // Pick up an Accessibility grant made in System Settings while this window is open.
        .task {
            while !Task.isCancelled {
                settings.retryMediaKeys()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    @ViewBuilder private var mediaKeyStatus: some View {
        if settings.mediaKeysActive {
            StatusDot(true, "Active")
        } else {
            HStack(spacing: 8) {
                StatusDot(false, "Needs Accessibility access")
                Button("Open Privacy Settings…") { DeepLink.openPrivacy("Privacy_Accessibility") }
                    .controlSize(.small)
            }
            NoteText("Turn on Preferences under Privacy & Security › Accessibility. It takes effect right away.")
        }
    }
}

/// Click, then press the new key combination. Esc cancels, ⌫ clears.
private struct ShortcutRecorder: View {
    @State private var recording = false
    @State private var monitor: Any?
    @State private var hint: String?
    private var settings: AppSettings { .shared }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                recording ? stop() : start()
            } label: {
                Text(recording ? "Press a shortcut…" : (settings.shortcut?.display ?? "Record Shortcut"))
                    .frame(minWidth: 130)
            }
            if settings.shortcut != nil, !recording {
                Button("Clear") { settings.setShortcut(nil) }.controlSize(.small)
            }
            if let hint { Text(hint).font(.system(size: 11)).foregroundStyle(.secondary) }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        hint = nil
        settings.suspendShortcut()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            switch Int(event.keyCode) {
            case 53: // Esc
                stop()
            case 51 where event.modifierFlags.intersection(KeyShortcut.relevantModifiers).isEmpty: // ⌫
                settings.setShortcut(nil)
                stop()
            default:
                if let shortcut = KeyShortcut(event: event) {
                    let accepted = settings.setShortcut(shortcut)
                    stop()
                    if !accepted { hint = "That shortcut isn't available" }
                } else {
                    hint = "Use ⌘ or ⌃ with a key"
                }
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { settings.resumeShortcut() }
        recording = false
    }
}
