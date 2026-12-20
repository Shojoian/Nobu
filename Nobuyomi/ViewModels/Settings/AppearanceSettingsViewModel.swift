import Combine
import Foundation

@MainActor
final class AppearanceSettingsViewModel: ObservableObject {
    /// The title pages read this key from the app's defaults.
    static let coverBackgroundKey = "nobu_title_cover_background"

    @Published private(set) var currentTheme: AppThemePreference
    @Published private(set) var alert: SettingsAlert?
    @Published private(set) var showsGlobalTab: Bool
    @Published private(set) var showsHistoryTab: Bool
    @Published private(set) var showsCoverBehindTitlePages: Bool
    @Published private(set) var appIconName: String?
    @Published private(set) var appIconFailure: String?

    let availableThemes = AppThemePreference.allCases
    let supportsAlternateIcons: Bool

    private let settingsStore: AppSettingsStore
    private let displayPreferences: any AppearanceDisplayPreferences
    private let appIcons: any AlternateAppIconSetting
    private var cancellables = Set<AnyCancellable>()

    init(
        settingsStore: AppSettingsStore,
        displayPreferences: any AppearanceDisplayPreferences = SystemAppearanceDisplayPreferences(),
        appIcons: any AlternateAppIconSetting = SystemAlternateAppIcon()
    ) {
        self.settingsStore = settingsStore
        self.displayPreferences = displayPreferences
        self.appIcons = appIcons
        currentTheme = settingsStore.appTheme
        showsGlobalTab = displayPreferences.bool(forKey: AppTabVisibility.globalKey, defaultValue: true)
        showsHistoryTab = displayPreferences.bool(forKey: AppTabVisibility.historyKey, defaultValue: true)
        showsCoverBehindTitlePages = displayPreferences.bool(forKey: Self.coverBackgroundKey, defaultValue: false)
        appIconName = appIcons.alternateIconName
        supportsAlternateIcons = appIcons.supportsAlternateIcons

        settingsStore.$appTheme
            .sink { [weak self] theme in
                self?.currentTheme = theme
            }
            .store(in: &cancellables)
    }

    func selectTheme(_ theme: AppThemePreference) async {
        do {
            try await settingsStore.set(theme, for: AppPreferenceCatalog.appTheme)
            currentTheme = settingsStore.appTheme
            alert = nil
        } catch {
            currentTheme = settingsStore.appTheme
            alert = .saveFailed
        }
    }

    func setShowsGlobalTab(_ value: Bool) {
        displayPreferences.setBool(value, forKey: AppTabVisibility.globalKey)
        showsGlobalTab = value
    }

    func setShowsHistoryTab(_ value: Bool) {
        displayPreferences.setBool(value, forKey: AppTabVisibility.historyKey)
        showsHistoryTab = value
    }

    func setShowsCoverBehindTitlePages(_ value: Bool) {
        displayPreferences.setBool(value, forKey: Self.coverBackgroundKey)
        showsCoverBehindTitlePages = value
    }

    /// Shown when iOS refuses the icon change. iOS gives only a code here,
    /// such as OSStatus -54 when the install can't change its own icon, as
    /// with LiveContainer, so the message says that plainly instead.
    static var appIconFailureMessage: String {
        String(localized: "This copy of Nobuyomi can't change its icon. Installs through LiveContainer usually can't, while AltStore and SideStore installs can.", comment: "Appearance settings: shown when iOS refuses to change the app icon")
    }

    /// `nil` is the app's own icon.
    func selectAppIcon(_ name: String?) async {
        guard name != appIconName else { return }
        do {
            try await appIcons.setAlternateIconName(name)
            appIconFailure = nil
            appIconName = name
        } catch {
            appIconFailure = Self.appIconFailureMessage
        }
    }

    func dismissAlert() {
        alert = nil
    }
}
