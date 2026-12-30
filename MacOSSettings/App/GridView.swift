import SwiftUI

/// The classic "Show All" icon grid: one band per category with alternating backgrounds.
struct GridView: View {
    @Environment(AppModel.self) private var model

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
    }
}

private struct PaneTile: View {
    @Environment(AppModel.self) private var model
    let pane: Pane

    private var highlighted: Bool { model.matchingPaneIDs.contains(pane.id) }
    private var dimmed: Bool { model.isSearching && !highlighted }

    var body: some View {
        Button {
            model.open(pane.id)
        } label: {
            VStack(spacing: 4) {
                PaneIconView(icon: pane.icon, size: 40)
                    .background {
                        if highlighted {
                            Circle()
                                .fill(RadialGradient(colors: [.white.opacity(0.95), .white.opacity(0)],
                                                     center: .center, startRadius: 6, endRadius: 40))
                                .frame(width: 84, height: 84)
                                .blendMode(.plusLighter)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .opacity(dimmed ? 0.3 : 1)
        .animation(.easeOut(duration: 0.15), value: model.searchText)
        .help(pane.title)
    }
}
