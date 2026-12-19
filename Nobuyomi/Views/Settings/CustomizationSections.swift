import SwiftUI

/// Settings > Appearance: the accent color and how sources lay out their titles.
struct AccentAndLayoutSections: View {
    @State private var customization = CustomizationPreferences.shared

    private let columns = [GridItem(.adaptive(minimum: 52), spacing: 12)]

    var body: some View {
        Section {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(AppAccent.allCases) { accent in
                    Button {
                        customization.accent = accent
                    } label: {
                        Circle()
                            .fill(accent.color)
                            .frame(width: 44, height: 44)
                            .overlay {
                                if customization.accent == accent {
                                    Image(systemName: "checkmark")
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(accent.foreground)
                                }
                            }
                            .overlay(Circle().strokeBorder(.primary.opacity(0.12), lineWidth: 1))
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(accent.title))
                    .accessibilityAddTraits(customization.accent == accent ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text("Accent Color")
        } footer: {
            Text("Buttons, links, badges and selections use this color.")
        }

        Section {
            Picker("Default Layout", selection: $customization.defaultSourceLayout) {
                ForEach(SourceLayout.allCases) { layout in
                    Label(layout.title, systemImage: layout.systemImage).tag(layout)
                }
            }
            if customization.customizedSourceCount > 0 {
                Button("Use the Default for Every Source") { customization.resetLayouts() }
            }
        } header: {
            Text("Browsing")
        } footer: {
            Text("Each source can have its own layout: pick it in the source's More menu.")
        }
    }
}

/// Settings > Reading and Watching: reading setups and player presets to put on at once.
struct PresetSections: View {
    @State private var customization = CustomizationPreferences.shared
    @State private var preferences = PlaybackPreferences.shared
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        Section {
            ForEach(ReaderPreset.allCases) { preset in
                Button {
                    customization.apply(preset, to: preferences)
                } label: {
                    presetRow(
                        title: preset.title,
                        detail: preset.detail,
                        isOn: preferences.readingMode == preset.readingMode
                            && preferences.opensLongStripsAsWebtoon == preset.opensLongStripsAsWebtoon
                    )
                }
            }
        } header: {
            Text("Reading Presets")
        }

        Section {
            ForEach(PlayerPreset.builtIn) { preset in
                presetButton(preset)
            }
            ForEach(customization.savedPresets) { preset in
                presetButton(preset)
            }
            .onDelete { customization.deletePresets(at: $0) }
            Button {
                name = ""
                naming = true
            } label: {
                Label("Save Current Settings", systemImage: "plus")
            }
        } header: {
            Text("Player Presets")
        } footer: {
            Text("A preset sets Play Next Episode, Force Landscape, the skip intro options and the player's gestures together. Swipe left on a saved preset to delete it.")
        }
        .alert("Save Preset", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Save") { customization.savePreset(named: name, from: preferences) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saves the player settings as they are now.")
        }
    }

    private func presetButton(_ preset: PlayerPreset) -> some View {
        Button {
            customization.apply(preset, to: preferences)
        } label: {
            presetRow(title: preset.name, detail: summary(of: preset), isOn: customization.matches(preset, preferences))
        }
    }

    private func presetRow(title: String, detail: String, isOn: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isOn {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .accessibilityLabel(Text("In Use"))
            }
        }
    }

    private func summary(of preset: PlayerPreset) -> String {
        var parts: [String] = []
        if preset.playsNext { parts.append(String(localized: "plays next")) }
        if preset.forcesLandscape { parts.append(String(localized: "landscape")) }
        if preset.skipsIntroAutomatically { parts.append(String(localized: "skips intros")) }
        if preset.swipesBrightnessAndVolume || preset.swipesToSeek {
            parts.append(String(localized: "swipe gestures"))
        } else {
            parts.append(String(localized: "no swipe gestures"))
        }
        if preset.holdRate > 1 { parts.append(String(localized: "hold for \(String(format: "%g", preset.holdRate))x")) }
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
