import AppKit

/// Opens panes of Apple's System Settings via the `x-apple.systempreferences:` URL scheme.
/// IDs come from the settings extensions' Info.plists (see research/00-architecture-and-mechanisms.md).
enum DeepLink {
    static func open(_ paneID: String, anchor: String? = nil) {
        var string = "x-apple.systempreferences:\(paneID)"
        if let anchor { string += "?\(anchor)" }
        if let url = URL(string: string) {
            NSWorkspace.shared.open(url)
        }
    }

    /// Legacy privacy anchors, still accepted by the Privacy & Security pane.
    static func openPrivacy(_ anchor: String) {
        open("com.apple.preference.security", anchor: anchor)
    }
}
