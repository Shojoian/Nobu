import SwiftUI

/// Buttons in the player that run mpv commands, as Aniyomi's custom buttons run Lua. Kept in
/// Files under Player as buttons.json, next to an input.conf whose titled bindings are buttons too.
struct PlayerButtonsSettingsView: View {
    @State private var buttons: [MPVButton] = []
    @State private var fromInputConf: [MPVButton] = []
    @State private var scripts: [String] = []
    @State private var saveError: String?
    @State private var editing: MPVButton?

    var body: some View {
        Form {
            Section {
                if buttons.isEmpty {
                    Text("No buttons yet. Add one, or start from the examples.")
                        .foregroundStyle(.secondary)
                }
                ForEach(buttons) { button in
                    Button { editing = button } label: { row(button) }
                        .foregroundStyle(.primary)
                }
                .onMove { from, to in
                    buttons.move(fromOffsets: from, toOffset: to)
                    save()
                }
                .onDelete { offsets in
                    buttons.remove(atOffsets: offsets)
                    save()
                }
                Button {
                    editing = MPVButton(id: MPVButtons.nextID(after: buttons), title: "", press: "", isPrimary: buttons.isEmpty)
                } label: {
                    Label("Add Button", systemImage: "plus")
                }
                if buttons.isEmpty {
                    Button {
                        buttons = MPVButtons.examples(startingAt: MPVButtons.nextID(after: buttons))
                        save()
                    } label: {
                        Label("Add Example Buttons", systemImage: "wand.and.stars")
                    }
                }
            } header: {
                Text("Your Buttons")
            } footer: {
                Text("The starred button shows in the player; the others are in its \(Image(systemName: "wand.and.stars")) menu. Buttons show while a video plays with mpv.")
            }

            Section {
                ForEach(fromInputConf) { button in row(button) }
                NavigationLink("Edit input.conf") { InputConfEditor() }
            } header: {
                Text("From input.conf")
            } footer: {
                Text("A binding becomes a button when it ends with #! and a title, such as CTRL+1 cycle deband #! Deband, or when it changes the shaders, as Anime4K's does. Keys themselves do nothing on a touch screen.")
            }

            if !scripts.isEmpty {
                Section {
                    ForEach(scripts, id: \.self) { name in
                        Label(name, systemImage: "exclamationmark.triangle")
                    }
                } header: {
                    Text("Scripts")
                } footer: {
                    Text("These can't run: mpv on iPhone and iPad is built without Lua and JavaScript. A button can often do the same with mpv's own commands.")
                }
            }

            Section {
                Text(Self.help)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Writing a Button")
            }
        }
        .navigationTitle("Player Buttons")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .onAppear(perform: load)
        .refreshable { load() }
        .sheet(item: $editing) { button in
            NavigationStack {
                PlayerButtonEditor(button: button, takenTitles: Set(buttons.filter { $0.id != button.id }.map(\.title))) { saved in
                    if let index = buttons.firstIndex(where: { $0.id == saved.id }) {
                        buttons[index] = saved
                    } else {
                        buttons.append(saved)
                    }
                    if saved.isPrimary {
                        for index in buttons.indices where buttons[index].id != saved.id { buttons[index].isPrimary = false }
                    }
                    save()
                }
            }
        }
        .alert("Couldn't save the buttons", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    static let help = String(localized: """
    Each line is one of mpv's commands, as input.conf writes them: cycle deband, set sub-scale 1.2, \
    change-list glsl-shaders toggle "~~/shaders/Anime4K_Upscale_CNN_x2_M.glsl", seek 85. \
    show-text "Deband: ${deband}" shows a line over the video. ~~/shaders/ is Player > Shaders in Files.

    Lines from Aniyomi's buttons work when each is one call with plain values, such as \
    mp.set_property("deband", "yes"), mp.command("cycle deband") or aniyomi.seek_by(85). \
    Lines that need Lua itself, such as local, if or mp.get_property, can't run here.
    """)

    private func row(_ button: MPVButton) -> some View {
        let problem = MPVButtons.program(button.press, id: button.id, isPrimary: button.isPrimary).problem
        return HStack {
            if button.isPrimary {
                Image(systemName: "star.fill")
                    .foregroundStyle(Color.nobuAccent)
                    .accessibilityLabel(Text("In the player"))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(button.title)
                if let problem {
                    Text(problem)
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else {
                    Text(button.press.components(separatedBy: .newlines).first ?? "")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func load() {
        MPVUserConfig.prepare()
        buttons = MPVButtons.loadCustom()
        fromInputConf = MPVButtons.buttons(fromInputConf: MPVButtons.loadInputConf())
        scripts = MPVButtons.scripts()
    }

    private func save() {
        do {
            try MPVButtons.saveCustom(buttons)
        } catch {
            saveError = error.localizedDescription
        }
    }
}

/// One button's title and lines.
struct PlayerButtonEditor: View {
    @State var button: MPVButton
    let takenTitles: Set<String>
    let onSave: (MPVButton) -> Void
    @Environment(\.dismiss) private var dismiss

    init(button: MPVButton, takenTitles: Set<String>, onSave: @escaping (MPVButton) -> Void) {
        _button = State(initialValue: button)
        self.takenTitles = takenTitles
        self.onSave = onSave
    }

    private var trimmedTitle: String { button.title.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        Form {
            Section {
                TextField("Title", text: $button.title)
                Toggle("Show in the Player", isOn: $button.isPrimary)
            } footer: {
                if takenTitles.contains(trimmedTitle) {
                    Text("Another button has this title.")
                        .foregroundStyle(.orange)
                } else {
                    Text("One button shows in the player; turning this on moves the star here. In its lines, $id is \(button.id).")
                }
            }
            lines("On a Tap", text: $button.press)
            lines("On a Long Press", text: $button.longPress)
            lines("When a Video Opens", text: $button.startup)
        }
        .navigationTitle(trimmedTitle.isEmpty ? String(localized: "New Button") : trimmedTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    button.title = trimmedTitle
                    onSave(button)
                    dismiss()
                }
                .disabled(trimmedTitle.isEmpty || takenTitles.contains(trimmedTitle) || button.press.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func lines(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        Section {
            TextEditor(text: text)
                .font(.system(.footnote, design: .monospaced))
                .frame(minHeight: 90)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } header: {
            Text(title)
        } footer: {
            if let problem = MPVButtons.program(text.wrappedValue, id: button.id, isPrimary: button.isPrimary).problem {
                Text(problem)
                    .foregroundStyle(.orange)
            }
        }
    }
}

/// input.conf, kept in Files under Player.
private struct InputConfEditor: View {
    @State private var text = ""
    @State private var saved = ""
    @State private var saveError: String?

    var body: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(minHeight: 240)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save") {
                    do {
                        try MPVButtons.saveInputConf(text)
                        saved = text
                    } catch {
                        saveError = error.localizedDescription
                    }
                }
                .disabled(text == saved)
            } footer: {
                Text("Anime4K's input.conf can be pasted here as it is. Its CTRL+1 to CTRL+6 modes become buttons titled by their show-text.")
            }
        }
        .navigationTitle("input.conf")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            text = MPVButtons.loadInputConf()
            saved = text
        }
        .alert("Couldn't save input.conf", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }
}
