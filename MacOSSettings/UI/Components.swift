import SwiftUI

// MARK: - Layout

/// Classic two-column preference layout: right-aligned labels, controls on the left.
/// Use SwiftUI controls with a label, e.g. `Toggle("Automatically hide", isOn: …)`
/// or `Picker("Position on screen:", …)` inside it.
struct PrefForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { content }
            .formStyle(.columns)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// A row in a `PrefForm` with a label and arbitrary content.
struct PrefRow<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        LabeledContent(label) { content }
    }
}

/// Small grey explanatory text, as used under controls in the classic panes.
struct NoteText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A group box with a title, like the boxed sections of old panes.
struct PrefBox<Content: View>: View {
    let title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
        } label: {
            if let title { Text(title).font(.system(size: 12, weight: .semibold)) }
        }
    }
}

/// Read-only "label: value" line.
struct InfoRow: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        LabeledContent(label) {
            Text(value).textSelection(.enabled).foregroundStyle(.secondary)
        }
    }
}

/// Coloured status dot with text ("● On").
struct StatusDot: View {
    let on: Bool
    let text: String

    init(_ on: Bool, _ text: String) {
        self.on = on
        self.text = text
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(on ? Color.green : Color.secondary.opacity(0.5)).frame(width: 9, height: 9)
            Text(text)
        }
    }
}

/// A setting that this app can't change; opens the matching System Settings pane instead.
struct SystemSettingsLink: View {
    let title: String
    let paneID: String
    var anchor: String? = nil
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { NoteText(detail) }
            }
            Spacer()
            Button("Open…") { DeepLink.open(paneID, anchor: anchor) }
                .controlSize(.small)
        }
    }
}

/// Banner for panes (or parts of panes) where macOS only allows changes in System Settings.
struct UnsupportedBanner: View {
    let message: String
    init(_ message: String) { self.message = message }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(.secondary).font(.system(size: 18))
            Text(message).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
    }
}

/// Shows a spinner while `load` runs, then the content built from its result.
struct AsyncContent<Value, Content: View>: View {
    let load: () async -> Value
    @ViewBuilder let content: (Value, _ reload: @escaping () -> Void) -> Content
    @State private var value: Value?
    @State private var generation = 0

    var body: some View {
        Group {
            if let value {
                content(value) { generation += 1 }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 60)
            }
        }
        .task(id: generation) { value = await load() }
    }
}

// MARK: - Controls bound to `defaults`

/// A checkbox bound to a boolean preference.
struct DefaultsToggle: View {
    let title: String
    let domain: String
    let key: String
    var host: PrefHost = .any
    var defaultValue: Bool = false
    /// Store the opposite of what the checkbox shows (for keys like `NSQuitAlwaysKeepsWindows`).
    var inverted: Bool = false
    var kicks: [Kick] = []
    var onChange: ((Bool) -> Void)? = nil

    @State private var isOn = false
    @State private var loaded = false

    var body: some View {
        Toggle(title, isOn: Binding(
            get: { isOn },
            set: { newValue in
                isOn = newValue
                Prefs.set(key, inverted ? !newValue : newValue, domain: domain, host: host)
                Kick.apply(kicks)
                onChange?(newValue)
            }
        ))
        .onAppear {
            guard !loaded else { return }
            let stored = Prefs.bool(key, domain: domain, host: host, default: inverted ? !defaultValue : defaultValue)
            isOn = inverted ? !stored : stored
            loaded = true
        }
    }
}

/// A picker bound to a preference. `nil` as an option value removes the key (system default).
struct DefaultsPicker<Value: Hashable>: View {
    let title: String
    let domain: String
    let key: String
    var host: PrefHost = .any
    let defaultValue: Value?
    let options: [(Value?, String)]
    var style: Style = .menu
    var kicks: [Kick] = []
    /// Called with the value shown, on load and after each change.
    var onChange: ((Value?) -> Void)? = nil

    enum Style { case menu, radio, radioHorizontal, segmented }

    @State private var selection: Value?
    @State private var loaded = false

    var body: some View {
        let picker = Picker(title, selection: Binding(
            get: { selection },
            set: { newValue in
                selection = newValue
                Prefs.set(key, newValue, domain: domain, host: host)
                Kick.apply(kicks)
                onChange?(newValue)
            }
        )) {
            ForEach(options.indices, id: \.self) { index in
                Text(options[index].1).tag(options[index].0)
            }
        }
        .onAppear {
            guard !loaded else { return }
            selection = (Prefs.value(key, domain: domain, host: host) as? Value) ?? defaultValue
            loaded = true
            onChange?(selection)
        }

        switch style {
        case .menu: picker.pickerStyle(.menu).fixedSize()
        case .radio: picker.pickerStyle(.radioGroup)
        case .radioHorizontal: picker.pickerStyle(.radioGroup).horizontalRadioGroupLayout()
        case .segmented: picker.pickerStyle(.segmented).fixedSize()
        }
    }
}

/// A slider with min/max captions, bound to a numeric preference. Writes when the drag ends.
struct DefaultsSlider: View {
    let title: String
    let domain: String
    let key: String
    var host: PrefHost = .any
    let defaultValue: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var minLabel: String? = nil
    var maxLabel: String? = nil
    /// Store as Int instead of Double (e.g. Dock `tilesize`).
    var storeAsInt: Bool = false
    /// Maps slider position → stored value (and back), for non-linear keys like KeyRepeat.
    var transform: ((Double) -> Double)? = nil
    var inverseTransform: ((Double) -> Double)? = nil
    var kicks: [Kick] = []

    @State private var value: Double = 0
    @State private var loaded = false

    var body: some View {
        LabeledSlider(title: title, value: $value, range: range, step: step,
                      minLabel: minLabel, maxLabel: maxLabel) {
            let stored = transform?(value) ?? value
            Prefs.set(key, storeAsInt ? Int(stored.rounded()) as Any : stored as Any, domain: domain, host: host)
            Kick.apply(kicks)
        }
        .onAppear {
            guard !loaded else { return }
            let stored = Prefs.get(key, domain: domain, host: host, default: defaultValue)
            value = min(max(inverseTransform?(stored) ?? stored, range.lowerBound), range.upperBound)
            loaded = true
        }
    }
}

/// Slider with min/max captions underneath, used by `DefaultsSlider` and for live values (volume, brightness).
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    var minLabel: String? = nil
    var maxLabel: String? = nil
    /// Called when the user finishes dragging.
    var onCommit: () -> Void = {}
    /// Called continuously while dragging (for live controls like volume).
    var onLiveChange: ((Double) -> Void)? = nil

    var body: some View {
        LabeledContent(title) {
            VStack(spacing: 1) {
                Group {
                    if let step {
                        Slider(value: liveBinding, in: range, step: step) { if !$0 { onCommit() } }
                    } else {
                        Slider(value: liveBinding, in: range) { if !$0 { onCommit() } }
                    }
                }
                .frame(width: 260)
                if minLabel != nil || maxLabel != nil {
                    HStack {
                        Text(minLabel ?? "")
                        Spacer()
                        Text(maxLabel ?? "")
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 260)
                }
            }
        }
    }

    private var liveBinding: Binding<Double> {
        Binding(get: { value }, set: { value = $0; onLiveChange?($0) })
    }
}

// MARK: - Classic tabs

extension ContainerValues {
    @Entry var prefTabTitle: String? = nil
    @Entry var prefTabTag: AnyHashable? = nil
}

extension View {
    /// Marks a child of `PrefTabView` as a tab with this title (and optional tag for a selection binding).
    func prefTab(_ title: String, tag: AnyHashable? = nil) -> some View {
        containerValue(\.prefTabTitle, title).containerValue(\.prefTabTag, tag)
    }
}

/// Classic System Preferences tabs: a segmented control straddling the top edge of a group box.
/// SwiftUI's own `TabView` is unusable here on macOS 26+: the automatic style moves into the toolbar and the
/// grouped style collapses the tab bar to a single segment.
///
///     PrefTabView {
///         KeyboardTab().prefTab("Keyboard")
///         TextTab().prefTab("Text")
///     }
struct PrefTabView<Content: View>: View {
    private let content: Content
    private let selection: Binding<AnyHashable?>?
    @State private var index = 0

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = nil
    }

    /// Selection by tag: children must use `.prefTab("Title", tag: value)`.
    init<Selection: Hashable>(selection: Binding<Selection>, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = Binding(
            get: { AnyHashable(selection.wrappedValue) },
            set: { if let value = $0?.base as? Selection { selection.wrappedValue = value } }
        )
    }

    var body: some View {
        Group(subviews: content) { subviews in
            let current = currentIndex(in: subviews)
            ZStack(alignment: .top) {
                GroupBox {
                    Group {
                        if subviews.indices.contains(current) {
                            subviews[current]
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.top, 24)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 16)
                }
                .padding(.top, 11)

                Picker("", selection: Binding(
                    get: { current },
                    set: { newIndex in
                        index = newIndex
                        if let selection, subviews.indices.contains(newIndex) {
                            selection.wrappedValue = subviews[newIndex].containerValues.prefTabTag
                        }
                    }
                )) {
                    ForEach(subviews.indices, id: \.self) { i in
                        Text(subviews[i].containerValues.prefTabTitle ?? "Tab \(i + 1)").tag(i)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            .onAppear { selectPendingTab(in: subviews) }
            .onChange(of: AppModel.shared.pendingTab) { selectPendingTab(in: subviews) }
        }
    }

    /// Switches to the tab a search result asked for (`AppModel.pendingTab`), if this view has it.
    private func selectPendingTab(in subviews: SubviewsCollection) {
        let model = AppModel.shared
        guard let tab = model.pendingTab,
              let newIndex = subviews.firstIndex(where: { $0.containerValues.prefTabTitle == tab }) else { return }
        index = newIndex
        selection?.wrappedValue = subviews[newIndex].containerValues.prefTabTag
        model.pendingTab = nil
    }

    private func currentIndex(in subviews: SubviewsCollection) -> Int {
        guard let selection, let tag = selection.wrappedValue else { return index }
        return subviews.firstIndex { $0.containerValues.prefTabTag == tag } ?? 0
    }
}

// MARK: - Sidebar items selected by search

extension View {
    /// Lets search results select a sidebar item in this pane. `select` gets the requested item's title (the
    /// catalog's `section`) and returns whether it exists here.
    ///
    ///     List(…, selection: $selection) { … }
    ///         .prefSection { title in
    ///             guard let item = Item.allCases.first(where: { $0.title == title }) else { return false }
    ///             selection = item
    ///             return true
    ///         }
    func prefSection(_ select: @escaping (String) -> Bool) -> some View {
        modifier(PrefSectionModifier(select: select))
    }
}

private struct PrefSectionModifier: ViewModifier {
    let select: (String) -> Bool

    func body(content: Content) -> some View {
        content
            .onAppear(perform: apply)
            .onChange(of: AppModel.shared.pendingSection) { apply() }
    }

    private func apply() {
        guard let section = AppModel.shared.pendingSection, select(section) else { return }
        AppModel.shared.pendingSection = nil
    }
}
