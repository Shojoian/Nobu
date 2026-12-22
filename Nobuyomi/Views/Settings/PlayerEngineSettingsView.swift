import SwiftUI

/// Shaders and an mpv.conf for the second video engine. Both live in Files under Player, so a
/// shader such as Anime4K is added by copying its .glsl file into Player > Shaders.
struct PlayerEngineSettingsView: View {
    @State private var shaders: [String] = []
    @State private var selected: [String] = []
    @State private var config = ""
    @State private var savedConfig = ""
    @State private var saveError: String?

    var body: some View {
        Form {
            Section {
                if shaders.isEmpty {
                    Text("No shaders yet. In Files, open On My iPhone > Kura > Player > Shaders and copy .glsl files there.")
                        .foregroundStyle(.secondary)
                }
                ForEach(shaders, id: \.self) { name in
                    Toggle(isOn: Binding(
                        get: { selected.contains(name) },
                        set: { on in
                            selected.removeAll { $0 == name }
                            if on { selected.append(name) }
                            MPVUserConfig.setSelectedShaders(selected)
                        }
                    )) {
                        HStack {
                            Text(name)
                            if let order = selected.firstIndex(of: name), selected.count > 1 {
                                Text("\(order + 1)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Shaders")
            } footer: {
                Text("Shaders run in the order you turn them on, the next time a video opens in the second engine. Heavy ones, like Anime4K's larger modes, can make playback stutter on older devices.")
            }

            Section {
                NavigationLink {
                    PlayerButtonsSettingsView()
                } label: {
                    Label("Player Buttons", systemImage: "wand.and.stars")
                }
            } footer: {
                Text("Buttons in the player that run mpv commands, such as turning Anime4K on and off. They can come from an input.conf too.")
            }

            Section {
                TextEditor(text: $config)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(minHeight: 160)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save") { save() }
                    .disabled(config == savedConfig)
            } header: {
                Text("mpv.conf")
            } footer: {
                Text("One option a line, such as deband=yes or sub-scale=1.2. Lines starting with # are notes. Options Kura needs to show the video are left as they are. Takes effect the next time a video opens.")
            }
        }
        .navigationTitle("Shaders and mpv Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .refreshable { load() }
        .alert("Couldn't save mpv.conf", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private func load() {
        MPVUserConfig.prepare()
        shaders = MPVUserConfig.availableShaders()
        selected = MPVUserConfig.selectedShaders()
        config = MPVUserConfig.loadConfig()
        savedConfig = config
    }

    private func save() {
        do {
            try MPVUserConfig.saveConfig(config)
            savedConfig = config
        } catch {
            saveError = error.localizedDescription
        }
    }
}
