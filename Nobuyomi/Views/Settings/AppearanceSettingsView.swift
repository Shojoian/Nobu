import SwiftUI

struct AppearanceSettingsView: View {
    @StateObject private var viewModel: AppearanceSettingsViewModel

    init(viewModel: AppearanceSettingsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Form {
            Section(header: Text("Theme"), footer: Text("System follows your device's Light or Dark Mode setting.")) {
                Picker("Appearance", selection: Binding(
                    get: { viewModel.currentTheme },
                    set: { value in
                        Task { await viewModel.selectTheme(value) }
                    }
                )) {
                    ForEach(viewModel.availableThemes) { theme in
                        Text(theme.localizedTitle).tag(theme)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
            }
            AccentAndLayoutSections()
            Section {
                Toggle("Global", isOn: Binding(
                    get: { viewModel.showsGlobalTab },
                    set: { viewModel.setShowsGlobalTab($0) }
                ))
                Toggle("History", isOn: Binding(
                    get: { viewModel.showsHistoryTab },
                    set: { viewModel.setShowsHistoryTab($0) }
                ))
            } header: {
                Text("Tabs")
            } footer: {
                Text("Library, Updates, Browse and More always show. On iPhone, Global opens from the globe in Browse.")
            }
            Section {
                Toggle("Cover Behind Title Pages", isOn: Binding(
                    get: { viewModel.showsCoverBehindTitlePages },
                    set: { viewModel.setShowsCoverBehindTitlePages($0) }
                ))
            } footer: {
                Text("Shows the title's cover, blurred, behind its whole page instead of only the top.")
            }
            AppIconSection(viewModel: viewModel)
            LaunchLogoSection()
        }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        .alert(item: Binding(
            get: { viewModel.alert },
            set: { alert in
                if alert == nil {
                    viewModel.dismissAlert()
                }
            }
        )) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK")) {
                    viewModel.dismissAlert()
                }
            )
        }
    }
}

/// Whether Kura's logo plays for a moment when the app opens.
private struct LaunchLogoSection: View {
    @AppStorage(LaunchLogoOverlay.settingKey) private var plays = true

    var body: some View {
        Section {
            Toggle("Logo Animation on Launch", isOn: $plays)
        } footer: {
            Text("Home Screen icons can't move, so the logo plays inside the app instead. It doesn't play when Reduce Motion is on.")
        }
    }
}

/// Other looks for the app's icon on the Home Screen.
private struct AppIconSection: View {
    private struct Choice: Identifiable {
        let name: String?
        let title: LocalizedStringKey
        let preview: String

        var id: String { name ?? "default" }
    }

    private let choices = [
        Choice(name: nil, title: "Classic", preview: "AppIcon"),
        Choice(name: "AppIcon-Dark", title: "Dark", preview: "AppIcon-Dark"),
        Choice(name: "AppIcon-Midnight", title: "Midnight", preview: "AppIcon-Midnight"),
        Choice(name: "AppIcon-Sakura", title: "Sakura", preview: "AppIcon-Sakura"),
        Choice(name: "AppIcon-Mono", title: "Mono", preview: "AppIcon-Mono")
    ]

    @ObservedObject var viewModel: AppearanceSettingsViewModel

    var body: some View {
        Section {
            ForEach(choices) { choice in
                Button {
                    Task { await viewModel.selectAppIcon(choice.name) }
                } label: {
                    HStack(spacing: 14) {
                        IconPreview(name: choice.preview)
                        Text(choice.title).foregroundStyle(.primary)
                        Spacer()
                        if viewModel.appIconName == choice.name {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
            }
        } header: {
            Text("App Icon")
        } footer: {
            if let failure = viewModel.appIconFailure { Text(failure) }
        }
        .disabled(!viewModel.supportsAlternateIcons)
    }
}

/// An app icon's picture; app icon sets can't be loaded by name, so this reads the bundle's file.
private struct IconPreview: View {
    let name: String

    var body: some View {
        Group {
            if let image = Self.image(named: name) {
                Image(uiImage: image).resizable()
            } else {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.quaternary)
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private static func image(named name: String) -> UIImage? {
        UIImage(named: name + "60x60") ?? UIImage(named: name)
    }
}
