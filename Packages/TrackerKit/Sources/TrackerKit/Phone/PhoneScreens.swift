import SwiftUI

#if os(iOS)
/// The whole iPhone and iPad app: Welcome until there is a favorite, then the cards with a top bar.
public struct PhoneRootView: View {
    @Bindable var model: AppModel
    @State private var showingAdd = false
    @State private var showingSettings = false
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme

    /// The tip jar shown in Settings; the app passes the App Store's, tests and sample mode a made-up one.
    let tips: TipJar?

    public init(model: AppModel, tips: TipJar? = nil) {
        self.model = model
        self.tips = tips
    }

    public var body: some View {
        Group {
            if model.favorites.isEmpty {
                PhoneWelcomeView(model: model)
            } else {
                NavigationStack {
                    PhoneCardsView(model: model, openSettings: { showingSettings = true })
                        .navigationTitle(Labels.appName)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button { showingAdd = true } label: { Label(Labels.add, systemImage: "plus") }
                                    .accessibilityIdentifier("toolbar-add")
                            }
                            ToolbarItemGroup(placement: .topBarTrailing) {
                                Button { model.openCurrentProfile() } label: { Label(Labels.openOnGitHub, systemImage: "arrow.up.right") }
                                    .accessibilityIdentifier("toolbar-open")
                                Button { showingSettings = true } label: { Label(Labels.settings, systemImage: "gearshape") }
                                    .accessibilityIdentifier("toolbar-settings")
                            }
                        }
                        .toolbarBackground(PhoneLayout.background(scheme), for: .navigationBar)
                }
            }
        }
        .background(PhoneLayout.background(scheme).ignoresSafeArea())
        .sheet(isPresented: $showingAdd) { PhoneAddSheet(model: model) }
        .sheet(isPresented: $showingSettings) { PhoneSettingsView(model: model, tips: tips) }
        .preferredColorScheme(model.appearance.colorScheme)
        .onAppear { model.openURLHandler = { url in openURL(url) } }
    }
}

/// One page per favorite, swiped sideways, with page dots below.
public struct PhoneCardsView: View {
    @Bindable var model: AppModel
    let openSettings: () -> Void
    @Environment(\.colorScheme) private var scheme

    public init(model: AppModel, openSettings: @escaping () -> Void = {}) {
        self.model = model
        self.openSettings = openSettings
    }

    public var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $model.index) {
                ForEach(Array(model.favorites.enumerated()), id: \.element) { i, login in
                    PhoneCardPage(model: model, login: login, openSettings: openSettings)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            if model.favorites.count > 1 {
                PageDots(count: model.favorites.count, index: model.index, size: 8)
                    .padding(.vertical, 10)
                    // For VoiceOver the dots are one control of a usable size: it says which person is
                    // shown, and a swipe up or down on it moves to the next or the one before.
                    // The stand-in carries the name tests look for ("page-dots"), so a test finds the
                    // 44 pt element and not the hidden dots under it (on iOS 26 it found the dots).
                    .accessibilityStandIn(AppWords.favoritePosition(model.index + 1, of: model.favorites.count), identifier: "page-dots")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: model.next()
                        case .decrement: model.previous()
                        @unknown default: break
                        }
                    }
            }
        }
        .background(PhoneLayout.background(scheme))
    }
}

/// One favorite's page: the card, or what is known instead (loading, or why it failed). Scrolls up
/// and down, and pulling down refreshes.
public struct PhoneCardPage: View {
    @Bindable var model: AppModel
    let login: String
    let openSettings: () -> Void
    /// A fixed "today" and "now" for pictures and tests; the app leaves it nil and uses the real clock.
    let fixedClock: (today: CivilDate, now: Date)?
    @Environment(\.colorScheme) private var scheme

    public init(model: AppModel, login: String, openSettings: @escaping () -> Void = {},
                fixedClock: (today: CivilDate, now: Date)? = nil) {
        self.model = model
        self.login = login
        self.openSettings = openSettings
        self.fixedClock = fixedClock
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                content(width: proxy.size.width, height: proxy.size.height)
                    .padding(PhoneLayout.padding)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .top)
            }
            .refreshable { await model.pullToRefresh() }
        }
        .accessibilityIdentifier("card-\(login)")
    }

    @ViewBuilder private func content(width: CGFloat, height: CGFloat) -> some View {
        if let snapshot = model.results[login]?.snapshot {
            let now = fixedClock?.now ?? Date()
            let today = fixedClock?.today ?? CivilDate(now)
            let isCurrent = model.current == login
            let layout = PhoneCardLayout(width: width, snapshot: snapshot, theme: model.theme, today: today,
                                         offlineMessage: model.offlineMessage(for: login, now: now), now: now,
                                         openSettings: openSettings,
                                         period: isCurrent ? period : .lastYear,
                                         yearPicker: yearPicker(selected: isCurrent ? model.selectedYear : nil),
                                         retryYear: { Task { await model.selectYear(model.selectedYear) } },
                                         activity: model.activityMonths(for: login), open: { model.open($0) },
                                         room: height - 2 * PhoneLayout.padding)
            layout
                // The iPad's panel also shows the month before: one small download, only when the
                // panel is on screen for the person being looked at.
                // Asked again after each refresh (a new "fetched at"): it does nothing once the month is loaded.
                .task(id: "\(isCurrent && layout.showsPanel) \(snapshot.fetchedAt.timeIntervalSince1970)") {
                    if isCurrent && layout.showsPanel { await model.loadEarlierActivity(for: login) }
                }
        } else if model.refreshing.contains(login) || model.results[login] == nil {
            ProgressView(AppWords.loading(login))
                .phoneFont("message")
                .frame(maxWidth: .infinity, minHeight: 360)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle").font(.title)
                Text(model.results[login]?.error?.errorDescription ?? AppWords.couldNotLoad(login))
                    .phoneFont("message")
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button(AppWords.tryAgain) { Task { await model.refresh(login) } }
                    .buttonStyle(.bordered)
            }
            .foregroundStyle(Palette(scheme).muted)
            .frame(maxWidth: .infinity, minHeight: 360)
        }
    }

    /// The past year picked under the graph, as far as it has loaded, or the usual last 12 months.
    private var period: ProfileCardView.Period {
        guard let year = model.selectedYear else { return .lastYear }
        switch model.yearLoad(for: login, year: year) {
        case .loaded(let snapshot)?: return .year(snapshot)
        case .failed(let error)?: return .failedYear(year, message: error.pastYearMessage(year))
        case .loading?, nil: return .loadingYear(year)
        }
    }

    /// Year buttons, only when GitHub lists at least one past year for this person.
    private func yearPicker(selected: Int?) -> YearPickerView? {
        let past = model.pastYears(for: login)
        guard !past.isEmpty, let current = model.currentYear(for: login) else { return nil }
        return YearPickerView(current: current, past: past, selected: selected) { year in
            Task { await model.selectYear(year) }
        }
    }
}

/// Picks the layout for the room there is: the iPhone layout when narrow; on an iPad's wide screen,
/// the card drawn as large as the room allows with the "Recent Activity" panel beside or under it.
public struct PhoneCardLayout: View {
    let width: CGFloat
    let snapshot: ProfileSnapshot
    let theme: ColorTheme
    let today: CivilDate
    let offlineMessage: String?
    let now: Date
    let openSettings: (() -> Void)?
    let period: ProfileCardView.Period
    let yearPicker: YearPickerView?
    let retryYear: (() -> Void)?
    /// True on an iPad. An iPhone always gets the iPhone layout, on its side too.
    let isPad: Bool
    /// The months for the iPad's panel, newest first.
    let activity: [ActivityMonth]
    let open: (URL) -> Void
    /// The height the screen has for the card (the iPhone layout fits itself to it); nil for no limit.
    let room: CGFloat?

    /// - Parameter isPad: nil asks the device; tests and pictures say which they mean.
    public init(width: CGFloat, snapshot: ProfileSnapshot, theme: ColorTheme, today: CivilDate = CivilDate(Date()),
                offlineMessage: String? = nil, now: Date = Date(), openSettings: (() -> Void)? = nil,
                period: ProfileCardView.Period = .lastYear, yearPicker: YearPickerView? = nil,
                retryYear: (() -> Void)? = nil, isPad: Bool? = nil, activity: [ActivityMonth] = [],
                open: @escaping (URL) -> Void = { _ in }, room: CGFloat? = nil) {
        self.room = room
        self.activity = activity
        self.open = open
        self.isPad = isPad ?? (UIDevice.current.userInterfaceIdiom == .pad)
        self.width = width
        self.snapshot = snapshot
        self.theme = theme
        self.today = today
        self.offlineMessage = offlineMessage
        self.now = now
        self.openSettings = openSettings
        self.period = period
        self.yearPicker = yearPicker
        self.retryYear = retryYear
    }

    /// The iPad sizes at this width, or nil for the iPhone layout: any iPhone (upright or on its
    /// side), or an iPad app in a narrow split view.
    public static func padMetrics(forWidth width: CGFloat, isPad: Bool) -> PadLayout.Metrics? {
        isPad ? PadLayout.metrics(width: width) : nil
    }

    /// True when this layout shows the "Recent Activity" panel (the iPad layout).
    var showsPanel: Bool { Self.padMetrics(forWidth: width, isPad: isPad) != nil }

    public var body: some View {
        if let m = Self.padMetrics(forWidth: width, isPad: isPad) {
            // iPad: the shared card, with six tiles, as large as the room allows.
            let card = ProfileCardView(snapshot: snapshot, theme: theme, today: today, offlineMessage: offlineMessage, now: now,
                                       openSettings: openSettings, period: period, yearPicker: yearPicker, retryYear: retryYear,
                                       layout: CardLayout(scale: m.scale, showsOverview: true), sixTiles: true)
                .environment(\.uiScale, m.scale)
                .frame(width: m.cardWidth)
            let panel = RecentActivityPanel(months: activity, theme: theme, open: open)
                .frame(width: m.panelWidth)
            Group {
                if m.panelBeside {
                    HStack(alignment: .top, spacing: PadLayout.gap) { card; panel }
                } else {
                    VStack(spacing: PadLayout.gap) { card; panel }
                }
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity)
        } else {
            PhoneCardView(snapshot: snapshot, theme: theme, today: today, offlineMessage: offlineMessage, now: now,
                          openSettings: openSettings, period: period, yearPicker: yearPicker, retryYear: retryYear, room: room)
        }
    }
}

extension View {
    /// Hides a small drawn thing from VoiceOver and puts one element of a finger's size (44 pt) in
    /// its place, with these words and this name for tests. Nothing changes for the eye or for a tap.
    /// (Growing the view itself with padding and taking the room back did not enlarge what VoiceOver
    /// sees: tried Dec 9, 2026, the system's audit still called it too small.)
    func accessibilityStandIn(_ label: String, identifier: String = "") -> some View {
        accessibilityHidden(true)
            .overlay {
                Color.clear
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel(label)
                    .accessibilityIdentifier(identifier)
            }
    }
}

/// First launch: the Mac app's welcome, sized for a phone.
public struct PhoneWelcomeView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var text = ""
    @State private var error: String?
    @State private var busy = false

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        let palette = Palette(scheme)
        ScrollView {
            VStack(spacing: 18) {
                BrandMark(theme: model.theme).frame(width: 56, height: 56)
                Text(AppWords.welcomeTitle)
                    .phoneFont("welcomeTitle", weight: .semibold)
                    .foregroundStyle(palette.fg)
                    .multilineTextAlignment(.center)
                Text(AppWords.welcomeBody)
                    .phoneFont("welcomeBody")
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PhoneAddField(text: $text, busy: busy, submit: submit)
                if busy { ProgressView() }
                if let error {
                    Text(error)
                        .phoneFont("error")
                        .foregroundStyle(PhoneLayout.errorColor(scheme))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("add-error")
                }
                Text(AppWords.welcomeFootnote)
                    .phoneFont("footnote")
                    .foregroundStyle(palette.muted)
            }
            .padding(.horizontal, 24)
            .padding(.top, 72)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(PhoneLayout.background(scheme).ignoresSafeArea())
    }

    private func submit() {
        busy = true
        Task {
            error = await model.addPerson(text)
            busy = false
        }
    }
}

/// The username field with its Add button, used by Welcome and by the Add sheet.
struct PhoneAddField: View {
    @Binding var text: String
    let busy: Bool
    let submit: () -> Void

    var body: some View {
        // The button sits under the field: side by side, the field's hint was cut off on a small iPhone.
        VStack(spacing: 12) {
            TextField(AppWords.addFieldPrompt, text: $text)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.done)
                .onSubmit(submit)
                .accessibilityLabel("GitHub username")
                .accessibilityIdentifier("add-field")
            Button(action: submit) { Text(Labels.add).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(busy)
                .accessibilityIdentifier("add-button")
        }
    }
}

/// The Add sheet: one field, the Mac app's messages under it.
public struct PhoneAddSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var text = ""
    @State private var error: String?
    @State private var busy = false

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                PhoneAddField(text: $text, busy: busy, submit: submit)
                if busy { ProgressView() }
                if let error {
                    Text(error)
                        .phoneFont("error")
                        .foregroundStyle(PhoneLayout.errorColor(scheme))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("add-error")
                }
                Spacer(minLength: 0)
            }
            .padding(PhoneLayout.padding)
            .navigationTitle(Labels.addAPerson)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(Labels.cancel) { dismiss() } }
            }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(model.appearance.colorScheme)
    }

    private func submit() {
        busy = true
        Task {
            error = await model.addPerson(text)
            busy = false
            if error == nil { dismiss() }
        }
    }
}
#endif
