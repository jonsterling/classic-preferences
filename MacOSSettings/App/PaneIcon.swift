import SwiftUI
import UniformTypeIdentifiers

/// Pane icons come from the system itself: the `com.apple.graphic-icon.*` types that System Settings
/// uses, app bundle icons, or (when the system has nothing suitable) an SF Symbol drawn in the same style.
enum PaneIcon {
    case uti(String)          // suffix of com.apple.graphic-icon.<name>
    case app(String)          // path to an app bundle
    case symbol(String, Color)

    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor
    var nsImage: NSImage? {
        switch self {
        case .uti(let name):
            return Self.cached("uti:" + name) {
                NSWorkspace.shared.icon(for: UTType("com.apple.graphic-icon." + name) ?? .data)
            }
        case .app(let path):
            return Self.cached("app:" + path) { NSWorkspace.shared.icon(forFile: path) }
        case .symbol:
            return nil
        }
    }

    @MainActor
    private static func cached(_ key: String, _ make: () -> NSImage) -> NSImage {
        if let image = cache[key] { return image }
        let image = make()
        cache[key] = image
        return image
    }
}

struct PaneIconView: View {
    let icon: PaneIcon
    var size: CGFloat = 40

    var body: some View {
        switch icon {
        case .symbol(let name, let color):
            // System icons have ~9% transparent padding; match it so tiles line up.
            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                .fill(color.gradient)
                .overlay(
                    Image(systemName: name)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white)
                )
                .padding(size * 0.09)
                .frame(width: size, height: size)
        default:
            if let image = icon.nsImage {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size, height: size)
            }
        }
    }
}
