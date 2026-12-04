import SwiftUI

#if os(iOS)
/// The whole iPhone and iPad app: Welcome until there is a favorite, then the cards with a top bar.
public struct PhoneRootView: View {
    @Bindable var model: AppModel
    @State private var showingAdd = false
    @State private var showingSettings = false
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme

    public init(model: AppModel) { self.model = model }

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
        .sheet(isPresented: $showingSettings) { PhoneSettingsView(model: model) }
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
                    .accessibilityIdentifier("page-dots")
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
                content(width: proxy.size.width)
                    .padding(PhoneLayout.padding)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .top)
            }
            .refreshable { await model.pullToRefresh() }
        }
        .accessibilityIdentifier("card-\(login)")
    }

    @ViewBuilder private func content(width: CGFloat) -> some View {
        if let snapshot = model.results[login]?.snapshot {
            let now = fixedClock?.now ?? Date()
            let today = fixedClock?.today ?? CivilDate(now)
            let isCurrent = model.current == login
            PhoneCardLayout(width: width, snapshot: snapshot, theme: model.theme, today: today,
                            offlineMessage: model.offlineMessage(for: login, now: now), now: now,
                            openSettings: openSettings,
                            period: isCurrent ? period : .lastYear,
                            yearPicker: yearPicker(selected: isCurrent ? model.selectedYear : nil),
                            retryYear: { Task { await model.selectYear(model.selectedYear) } })
        } else if model.refreshing.contains(login) || model.results[login] == nil {
            ProgressView(AppWords.loading(login))
                .font(PhoneLayout.font("message"))
                .frame(maxWidth: .infinity, minHeight: 360)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle").font(.title)
                Text(model.results[login]?.error?.errorDescription ?? AppWords.couldNotLoad(login))
                    .font(PhoneLayout.font("message"))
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
/// the Mac card itself.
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

    /// - Parameter isPad: nil asks the device; tests and pictures say which they mean.
    public init(width: CGFloat, snapshot: ProfileSnapshot, theme: ColorTheme, today: CivilDate = CivilDate(Date()),
                offlineMessage: String? = nil, now: Date = Date(), openSettings: (() -> Void)? = nil,
                period: ProfileCardView.Period = .lastYear, yearPicker: YearPickerView? = nil,
                retryYear: (() -> Void)? = nil, isPad: Bool? = nil) {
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

    /// How large the Mac card is drawn at this width (1 is its 520 pt design, up to 1.4), or nil for
    /// the iPhone layout: any iPhone (upright or on its side), or an iPad app in a narrow split view.
    public static func macCardScale(forWidth width: CGFloat, isPad: Bool) -> CGFloat? {
        guard isPad, width >= PhoneLayout.cardLayoutMinWidth else { return nil }
        let room = width - 2 * PhoneLayout.padding
        return min(PopoverSize.maxScale, max(1, room / PopoverSize.referenceWidth))
    }

    public var body: some View {
        if let scale = Self.macCardScale(forWidth: width, isPad: isPad) {
            // iPad: the Mac card itself, centered. On the Mac it sits in a popover 520 pt wide at
            // scale 1 with 16 pt around it, so the card is that much narrower.
            ProfileCardView(snapshot: snapshot, theme: theme, today: today, offlineMessage: offlineMessage, now: now,
                            openSettings: openSettings, period: period, yearPicker: yearPicker, retryYear: retryYear,
                            layout: CardLayout(scale: scale, showsOverview: true))
                .environment(\.uiScale, scale)
                .frame(width: (PopoverSize.referenceWidth - 32) * scale)
                .padding(.top, 8 * scale)
                .frame(maxWidth: .infinity)
        } else {
            PhoneCardView(snapshot: snapshot, theme: theme, today: today, offlineMessage: offlineMessage, now: now,
                          openSettings: openSettings, period: period, yearPicker: yearPicker, retryYear: retryYear)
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
                    .font(PhoneLayout.font("welcomeTitle", weight: .semibold))
                    .foregroundStyle(palette.fg)
                    .multilineTextAlignment(.center)
                Text(AppWords.welcomeBody)
                    .font(PhoneLayout.font("welcomeBody"))
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PhoneAddField(text: $text, busy: busy, submit: submit)
                if busy { ProgressView() }
                if let error {
                    Text(error)
                        .font(PhoneLayout.font("error"))
                        .foregroundStyle(PhoneLayout.errorColor(scheme))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("add-error")
                }
                Text(AppWords.welcomeFootnote)
                    .font(PhoneLayout.font("footnote"))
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
                        .font(PhoneLayout.font("error"))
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
