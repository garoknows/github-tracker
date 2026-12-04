import SwiftUI

#if os(macOS)
/// The menu bar popover: the current favorite's card, page dots with ◀ ▶, an Add row, and the footer.
public struct PopoverView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var adding = false
    @State private var addText = ""
    @State private var addError: String?
    @State private var addBusy = false
    @FocusState private var addFocused: Bool

    /// A fixed "today" and "now" for pictures and tests, so "Updated 4 min ago" doesn't depend on
    /// when they are drawn. The app leaves it nil and uses the real clock.
    let fixedClock: (today: CivilDate, now: Date)?

    public init(model: AppModel, fixedClock: (today: CivilDate, now: Date)? = nil) {
        self.model = model
        self.fixedClock = fixedClock
    }

    public var body: some View {
        Group {
            if model.favorites.isEmpty {
                WelcomeView(model: model)
            } else if model.screen == .settings {
                SettingsView(model: model)
            } else {
                cards
            }
        }
        // Only the cards resize; Welcome and Settings keep the 520 pt their rows are built for
        // (the color theme row alone needs about 470 pt).
        .frame(width: showsCards ? model.popoverWidth : PopoverSize.referenceWidth)
        .background { PopoverBackground() }
        .preferredColorScheme(model.appearance.colorScheme)
    }

    private var showsCards: Bool { !model.favorites.isEmpty && model.screen == .cards }

    /// The cards' scale: the popover's width over the 520 pt design, set by the resize grip.
    private var ui: CGFloat { model.cardLayout.scale }

    private var cards: some View {
        let palette = Palette(scheme)
        return VStack(spacing: 0) {
            VStack(spacing: 12 * ui) {
                cardContent
                    .id(model.current)
                    .transition(.opacity)
                navigation
            }
            .padding(16 * ui)

            if adding { addRow.padding(.horizontal, 16 * ui).padding(.bottom, 10 * ui) }

            Divider()
            // Words at every size (they scale with everything else); icons only as a last resort.
            ViewThatFits(in: .horizontal) {
                PopoverFooter(model: model, iconsOnly: false, toggleAdd: toggleAdd)
                PopoverFooter(model: model, iconsOnly: true, toggleAdd: toggleAdd)
            }
            .padding(.leading, 12 * ui)
            .padding(.trailing, PopoverFooter.trailingRoom(ui)) // room for the resize grip in the corner
            .padding(.vertical, 10 * ui)
            .foregroundStyle(palette.fg)
        }
        // Everything in the cards is drawn at one scale, so the popover looks the same at every size.
        .environment(\.uiScale, ui)
        .overlay(alignment: .bottomTrailing) { ResizeGrip(model: model).padding(1) }
        .animation(.easeInOut(duration: 0.18), value: model.index)
    }

    private func toggleAdd() {
        adding.toggle()
        addError = nil
        addFocused = adding
    }

    @ViewBuilder private var cardContent: some View {
        if let login = model.current {
            if let snap = model.results[login]?.snapshot {
                let now = fixedClock?.now ?? Date()
                ProfileCardView(snapshot: snap, theme: model.theme, today: fixedClock?.today ?? CivilDate(now),
                                offlineMessage: model.offlineMessage(for: login, now: now), now: now,
                                openSettings: { model.screen = .settings },
                                period: period(for: login),
                                yearPicker: yearPicker(for: login),
                                retryYear: { Task { await model.selectYear(model.selectedYear) } },
                                layout: model.cardLayout)
            } else if model.refreshing.contains(login) || model.results[login] == nil {
                ProgressView("Loading @\(login)…").frame(maxWidth: .infinity, minHeight: 360 * ui)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(.title)
                    Text(model.results[login]?.error?.errorDescription ?? "Couldn't load @\(login).")
                        .multilineTextAlignment(.center)
                    Button("Try again") { Task { await model.refresh(login) } }
                }
                .foregroundStyle(Palette(scheme).muted)
                .frame(maxWidth: .infinity, minHeight: 360 * ui)
            }
        }
    }

    /// The past year picked under the graph, as far as it has loaded, or the usual last 12 months.
    private func period(for login: String) -> ProfileCardView.Period {
        guard let year = model.selectedYear else { return .lastYear }
        switch model.yearLoad(for: login, year: year) {
        case .loaded(let snapshot)?: return .year(snapshot)
        case .failed(let error)?: return .failedYear(year, message: error.pastYearMessage(year))
        case .loading?, nil: return .loadingYear(year)
        }
    }

    /// Year buttons, only when GitHub lists at least one past year for this person.
    private func yearPicker(for login: String) -> YearPickerView? {
        let past = model.pastYears(for: login)
        guard !past.isEmpty, let current = model.currentYear(for: login) else { return nil }
        return YearPickerView(current: current, past: past, selected: model.selectedYear) { year in
            Task { await model.selectYear(year) }
        }
    }

    private var navigation: some View {
        HStack(spacing: 8 * ui) {
            navButton("arrowtriangle.left.fill", "Previous favorite") { model.previous() }
            HStack(spacing: 6 * ui) {
                ForEach(Array(model.favorites.enumerated()), id: \.offset) { i, login in
                    Button { model.index = i } label: {
                        Circle()
                            .fill(i == model.index ? Palette(scheme).fg : Palette(scheme).muted.opacity(0.45))
                            .frame(width: 7 * ui, height: 7 * ui)
                            .padding(2 * ui)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("Show @\(login)")
                    .accessibilityAddTraits(i == model.index ? .isSelected : [])
                }
            }
            navButton("arrowtriangle.right.fill", "Next favorite") { model.next() }
        }
        .opacity(model.favorites.count > 1 ? 1 : 0.4)
        .disabled(model.favorites.count < 2)
    }

    private func navButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10 * ui))
                .frame(width: 24 * ui, height: 24 * ui)
                .background(Circle().fill(Palette(scheme).surface))
                .overlay(Circle().strokeBorder(Palette(scheme).border))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled() // no ring on whichever button the popover focuses first
        .foregroundStyle(Palette(scheme).fg)
        .accessibilityLabel(label)
    }

    private var addRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Username, @handle, or github.com/name", text: $addText)
                    .textFieldStyle(.roundedBorder)
                    .focused($addFocused)
                    .onSubmit(submitAdd)
                    .accessibilityLabel("GitHub username")
                Button("Add", action: submitAdd).keyboardShortcut(.defaultAction).disabled(addBusy)
                Button("Cancel") { adding = false; addText = ""; addError = nil }
            }
            if addBusy { ProgressView().controlSize(.small) }
            if let addError {
                Text(addError).font(.system(size: 12)).foregroundStyle(Color(hex: scheme == .dark ? 0xff7b72 : 0xcf222e))
                    .accessibilityAddTraits(.isStaticText)
            }
        }
    }

    private func submitAdd() {
        addBusy = true
        Task {
            let error = await model.add(addText)
            addBusy = false
            addError = error
            if error == nil {
                adding = false
                addText = ""
            }
        }
    }
}

#endif

/// Solid panel behind the popover content (white or GitHub dark, like the mockup). The system's popover
/// glass depends on what's behind it and could stay dark under light text; a solid fill is always readable.
struct PopoverBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        (scheme == .dark ? Color(hex: 0x161b22) : Color.white).ignoresSafeArea()
    }
}

#if os(macOS)
/// First launch: one friendly field.
public struct WelcomeView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var text = ""
    @State private var error: String?
    @State private var busy = false

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        let palette = Palette(scheme)
        VStack(spacing: 14) {
            BrandMark(theme: model.theme).frame(width: 44, height: 44)
            Text("Welcome to Tracker for GitHub").font(.system(size: 18, weight: .semibold)).foregroundStyle(palette.fg)
            Text("Type a GitHub username to see their contribution graph and activity overview. You can add more people later.")
                .font(.system(size: 13)).foregroundStyle(palette.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField("garoknows", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(submit)
                    .accessibilityLabel("GitHub username")
                Button("Add", action: submit).keyboardShortcut(.defaultAction).disabled(busy)
            }
            if busy { ProgressView().controlSize(.small) }
            if let error {
                Text(error).font(.system(size: 12)).foregroundStyle(Color(hex: scheme == .dark ? 0xff7b72 : 0xcf222e))
            }
            Text("No account needed. Talks only to GitHub.")
                .font(.system(size: 11)).foregroundStyle(palette.muted)
            HStack {
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(palette.muted)
            }
        }
        .padding(24)
    }

    private func submit() {
        busy = true
        Task {
            error = await model.add(text)
            busy = false
        }
    }
}

#endif

/// The 3×3 green squares logo.
public struct BrandMark: View {
    let theme: ColorTheme
    @Environment(\.colorScheme) private var scheme
    public init(theme: ColorTheme) { self.theme = theme }
    public var body: some View {
        let levels = [1, 3, 2, 4, 2, 0, 3, 1, 4]
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<3, id: \.self) { r in
                GridRow {
                    ForEach(0..<3, id: \.self) { c in
                        RoundedRectangle(cornerRadius: 3).fill(theme.color(level: levels[r * 3 + c], scheme))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

#if os(macOS)
/// Settings, Reset and Quit are plain words in the footer, like before; icons only when narrow.
struct PlainFooterLabel: LabelStyle {
    let iconsOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        if iconsOnly { configuration.icon } else { configuration.title }
    }
}

/// Lets the footer switch label styles in one expression.
struct AnyLabelStyle: LabelStyle {
    private let make: (Configuration) -> AnyView
    init<S: LabelStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

/// The corner grip: drag sideways to change the width, up past half the chart to hide it, down to bring
/// it back. The size is saved as the new default; Reset in the footer undoes it.
struct ResizeGrip: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme

    struct DragStart: Equatable {
        let width: CGFloat
        let showsOverview: Bool
        let mouse: CGPoint
        let atScreenEdge: Bool
    }
    /// Resets by itself when a drag ends or is cancelled (say the popover closes mid-drag).
    @GestureState private var start: DragStart?

    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for i in 1...3 {
                let d = size.width * CGFloat(i) / 3.4
                lines.move(to: CGPoint(x: size.width - d, y: size.height))
                lines.addLine(to: CGPoint(x: size.width, y: size.height - d))
            }
            context.stroke(lines, with: .color(Palette(scheme).muted.opacity(0.8)), lineWidth: 1.1)
        }
        .frame(width: 12, height: 12)
        .padding(3)
        .contentShape(Rectangle())
        .modifier(ResizePointer())
        .gesture(
            // Screen coordinates: the popover itself moves and resizes while dragging.
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .updating($start) { _, start, _ in
                    let mouse = NSEvent.mouseLocation
                    if start == nil {
                        let screenMaxX = NSScreen.screens.first { $0.frame.contains(mouse) }?.frame.maxX ?? .infinity
                        start = DragStart(width: model.popoverWidth, showsOverview: model.showsOverview, mouse: mouse,
                                          atScreenEdge: PopoverSize.isAtScreenEdge(pointerX: mouse.x, screenMaxX: screenMaxX))
                    }
                    guard let s = start else { return }
                    model.resizePopover(
                        width: PopoverSize.width(start: s.width, dragX: mouse.x - s.mouse.x, atScreenEdge: s.atScreenEdge),
                        showsOverview: PopoverSize.showsOverview(start: s.showsOverview, dragDown: s.mouse.y - mouse.y,
                                                                 scale: PopoverSize.scale(forWidth: s.width)))
                }
        )
        .help("Drag to resize. Drag up to hide the Activity overview.")
        .accessibilityElement()
        .accessibilityLabel("Resize")
        .accessibilityValue("\(Int(model.popoverWidth)) points wide\(model.showsOverview ? "" : ", Activity overview hidden")")
        .accessibilityAdjustableAction { direction in
            let step: CGFloat = direction == .increment ? 40 : -40
            model.resizePopover(width: model.popoverWidth + step, showsOverview: model.showsOverview)
        }
        .accessibilityAction(named: model.showsOverview ? "Hide Activity overview" : "Show Activity overview") {
            model.resizePopover(width: model.popoverWidth, showsOverview: !model.showsOverview)
        }
    }
}

/// The system's corner-resize pointer over the grip (macOS 15 and later; earlier, the normal arrow).
/// Uses SwiftUI's pointer style, so nothing is left pushed if the popover closes mid-hover.
struct ResizePointer: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.pointerStyle(.frameResize(position: .bottomTrailing))
        } else {
            content
        }
    }
}

/// The popover's bottom row: Add, Refresh, Open on GitHub, then Settings, Reset and Quit.
/// Words when they fit, icons only in a narrow popover.
struct PopoverFooter: View {
    @Bindable var model: AppModel
    let iconsOnly: Bool
    let toggleAdd: () -> Void
    @Environment(\.uiScale) private var ui

    /// Space kept free on the right for the resize grip (which doesn't shrink below a usable size).
    static func trailingRoom(_ ui: CGFloat) -> CGFloat { max(22 * ui, 16) }

    var body: some View {
        HStack(spacing: 6 * ui) {
            Button(action: toggleAdd) { Label("Add", systemImage: "plus") }
                .buttonStyle(FooterButtonStyle())
                .help("Add a person")
                .accessibilityLabel("Add")
            Button { Task { await model.refreshCurrent() } } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(FooterButtonStyle())
            .disabled(model.current.map { model.refreshing.contains($0) } ?? true)
            .help("Refresh")
            .accessibilityLabel("Refresh")
            Button { model.openCurrentProfile() } label: { Label("Open on GitHub", systemImage: "arrow.up.right") }
                .buttonStyle(FooterButtonStyle())
                .help("Open on GitHub")
                .accessibilityLabel("Open on GitHub")
            Spacer(minLength: 4 * ui)
            Group {
                Button { model.screen = .settings } label: { Label("Settings", systemImage: "gearshape") }
                    .help("Settings")
                    .accessibilityLabel("Settings")
                // Only when there's a size to undo, so the default footer looks as it always did.
                if model.hasCustomSize {
                    Button { model.resetPopoverSize() } label: { Label("Reset", systemImage: "arrow.uturn.backward") }
                        .help("Back to the default size")
                        .accessibilityLabel("Reset size")
                }
                Button { NSApp.terminate(nil) } label: { Label("Quit", systemImage: "power") }
                    .help("Quit Tracker for GitHub")
                    .accessibilityLabel("Quit")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 2 * ui)
            .labelStyle(PlainFooterLabel(iconsOnly: iconsOnly))
        }
        .font(.system(size: 13 * ui))
        .labelStyle(iconsOnly ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon))
    }
}

/// The grey rounded buttons in the footer, like macOS's bordered buttons, but drawn at the popover's
/// scale: the system's own buttons keep a fixed padding and stop shrinking, which broke the footer
/// when the popover was made smaller.
struct FooterButtonStyle: ButtonStyle {
    @Environment(\.uiScale) private var ui
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 7 * ui)
            .padding(.vertical, 4 * ui)
            .background(RoundedRectangle(cornerRadius: 6 * ui).fill(Color.primary.opacity(configuration.isPressed ? 0.22 : 0.12)))
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 6 * ui))
    }
}
#endif
