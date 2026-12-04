import SwiftUI

#if os(iOS)
/// Settings on iPhone and iPad: favorites, the optional token, color theme, appearance, About.
/// The Mac-only settings (menu bar, launch at login, popover size, refresh interval, updates, Quit)
/// have no place here.
public struct PhoneSettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var token = ""

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        NavigationStack {
            List {
                favorites
                tokenSection
                look
                about
            }
            .navigationTitle(Labels.settings)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button(Labels.done) { dismiss() }.accessibilityIdentifier("settings-done")
                }
            }
        }
        .preferredColorScheme(model.appearance.colorScheme)
    }

    // MARK: Favorites

    private var favorites: some View {
        Section {
            ForEach(Array(model.favorites.enumerated()), id: \.element) { i, login in
                favoriteRow(login, isPrimary: i == 0)
                    // The last favorite stays, as on the Mac: without one the app goes back to Welcome.
                    .deleteDisabled(model.favorites.count < 2)
            }
            .onMove { model.move(fromOffsets: $0, toOffset: $1) }
            .onDelete { offsets in
                for login in offsets.map({ model.favorites[$0] }) { model.remove(login) }
            }
        } header: {
            Text(Labels.favorites).textCase(nil)
        } footer: {
            Text(PhoneSettingsView.favoritesNote)
        }
    }

    static let favoritesNote = "Up to 10 favorites. The first one is Primary: the app opens on it. Tap Edit to reorder or remove."

    private func favoriteRow(_ login: String, isPrimary: Bool) -> some View {
        let palette = Palette(scheme)
        let profile = model.results[login]?.snapshot?.profile ?? GitHubProfile(login: login, name: nil, avatarURL: nil)
        return HStack(spacing: 10) {
            AvatarView(profile: profile, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.displayName).font(PhoneLayout.font("login")).foregroundStyle(palette.fg)
                Text("@\(login)").font(PhoneLayout.font("updated")).foregroundStyle(palette.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.92)
            Spacer(minLength: 4)
            if isPrimary {
                Text(Labels.primary)
                    .font(PhoneLayout.font("updated"))
                    .foregroundStyle(ColorTheme.green.accent(scheme))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(ColorTheme.green.accent(scheme)))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("favorite-\(login)")
    }

    // MARK: Token

    private var tokenSection: some View {
        Section {
            SecureField(model.hasToken ? "Saved in Keychain" : "github_pat_…", text: $token)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("GitHub token")
                .accessibilityIdentifier("token-field")
            Button(Labels.saveAndTest) {
                let entered = token
                token = ""
                Task { await model.saveAndTestToken(entered) }
            }
            .disabled(token.isEmpty)
            .accessibilityIdentifier("token-save")
            if model.hasToken {
                Button(Labels.remove, role: .destructive) { model.removeToken() }
                    .accessibilityIdentifier("token-remove")
            }
        } header: {
            Text(Labels.gitHubToken).textCase(nil)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(model.tokenStatus ?? PlatformWords.tokenExplanation)
                    .accessibilityIdentifier("token-status")
                Text(AppWords.tokenPermissions)
                Link(Labels.createOne, destination: AppWords.createTokenURL)
            }
        }
    }

    // MARK: Look

    @ViewBuilder private var look: some View {
        Section {
            Picker(Labels.colorTheme, selection: $model.theme) {
                ForEach(ColorTheme.allCases) { theme in
                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            ForEach(1..<5, id: \.self) { level in
                                RoundedRectangle(cornerRadius: 2).fill(theme.color(level: level, scheme)).frame(width: 8, height: 16)
                            }
                        }
                        Text(theme.name)
                    }
                    .tag(theme)
                    .accessibilityLabel("\(theme.name) theme")
                }
            }
            .pickerStyle(.inline)
            .accessibilityIdentifier("theme-picker")
        }
        Section {
            Picker(Labels.appearance, selection: $model.appearance) {
                ForEach(Appearance.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("appearance-picker")
        } header: {
            Text(Labels.appearance).textCase(nil)
        }
    }

    // MARK: About

    private var about: some View {
        Section {
            LabeledContent(Labels.version, value: AppModel.version)
            Link(Labels.sourceCode, destination: AppModel.repoURL)
            Link(Labels.reportAnIssue, destination: AppModel.repoURL.appendingPathComponent("issues"))
            Link(Labels.privacy, destination: AppWords.privacyURL)
        } header: {
            Text(Labels.about).textCase(nil)
        } footer: {
            Text(AppWords.notAffiliated)
        }
    }
}
#endif
