import SwiftUI

/// The classic "Show All" icon grid: one band per category with alternating backgrounds.
struct GridView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(PaneRow.allCases.enumerated()), id: \.element) { index, row in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(PaneRegistry.panes(in: row)) { pane in
                        PaneTile(pane: pane)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(index.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.045))

                if index < PaneRow.allCases.count - 1 {
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 1)
                }
            }
        }
        .overlayPreferenceValue(HighlightedTiles.self) { centers in
            if colorScheme == .light && model.isSearching {
                GeometryReader { proxy in
                    let points = centers.map { proxy[$0] }
                    Canvas { context, size in
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.29)))
                        context.blendMode = .destinationOut
                        let radius: CGFloat = 48
                        let fade = Gradient(colors: [
                            .white.opacity(0.9), .white.opacity(0.72), .white.opacity(0.34), .white.opacity(0)
                        ])
                        for point in points {
                            // Bias the brightest part toward the icon while keeping the label in the glow.
                            let center = CGPoint(x: point.x, y: point.y - 4)
                            let bounds = CGRect(origin: center, size: .zero).insetBy(dx: -radius, dy: -radius)
                            context.fill(Path(ellipseIn: bounds), with: .radialGradient(
                                fade, center: center, startRadius: 4, endRadius: radius
                            ))
                        }
                    }
                }
                .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.isSearching)
    }
}

private struct HighlightedTiles: PreferenceKey {
    static let defaultValue: [Anchor<CGPoint>] = []

    static func reduce(value: inout [Anchor<CGPoint>], nextValue: () -> [Anchor<CGPoint>]) {
        value.append(contentsOf: nextValue())
    }
}

private struct PaneTile: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    let pane: Pane

    private var highlighted: Bool { model.matchingPaneIDs.contains(pane.id) }
    private var dimmed: Bool { colorScheme == .dark && model.isSearching && !highlighted }

    var body: some View {
        Button {
            // Finish the button click before laying out the next pane. Otherwise
            // SwiftUI is truncating the tab item titles for until one is clicked,
            // for unknown reasons.
            DispatchQueue.main.async { model.open(pane.id) }
        } label: {
            VStack(spacing: 4) {
                PaneIconView(icon: pane.icon, size: 40)
                    .overlay(alignment: .topTrailing) {
                        if Bookmarks.shared.contains(pane.id) {
                            BookmarkDot().offset(x: 8)
                        }
                    }
                Text(pane.title)
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 78)
            }
            .frame(width: 81, height: 80, alignment: .top)
            .anchorPreference(key: HighlightedTiles.self, value: .center) { center in
                colorScheme == .light && highlighted ? [center] : []
            }
            .background {
                if colorScheme == .dark && highlighted {
                    let colors: [Color] = [.white.opacity(0.32), .white.opacity(0.20), .white.opacity(0)]
                    Circle()
                        .fill(RadialGradient(colors: colors, center: .center, startRadius: 12, endRadius: 48))
                        .frame(width: 96, height: 96)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .bookmarkMenu(pane.id)
        .focusEffectDisabled()
        .opacity(dimmed ? 0.3 : 1)
        .animation(.easeOut(duration: 0.15), value: model.searchText)
        .help(pane.title)
    }
}
