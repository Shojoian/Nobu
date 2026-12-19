import SwiftUI

// The pieces the app's screens share: the tabs' one-line header and search field, filter chips,
// section titles, labeled action tiles, count badges, and the colored icon tiles of Settings and Browse.

/// The top of a tab on one line: its title, and its buttons together in one pill. Tabs show it in
/// place of the navigation bar (`nobuTabRoot()`); screens pushed on top keep theirs.
struct NobuTabHeader<Buttons: View>: View {
    private let title: Text
    private let buttons: Buttons
    private let hasButtons: Bool

    init(_ title: Text, @ViewBuilder buttons: () -> Buttons) {
        self.title = title
        self.buttons = buttons()
        hasButtons = true
    }

    var body: some View {
        HStack(spacing: 12) {
            title
                .font(SumiFont.screenTitle)
                .tracking(-0.8)
                .foregroundStyle(Color.sumiInk)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            if hasButtons {
                NobuButtonPill { buttons }
            }
        }
        .frame(minHeight: 44)
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 6)
    }
}

extension NobuTabHeader where Buttons == EmptyView {
    init(_ title: Text) {
        self.title = title
        buttons = EmptyView()
        hasButtons = false
    }
}

/// Buttons grouped in one capsule, as at the end of a header. Use `NobuPillIcon` or `NobuPillText`
/// as their labels.
struct NobuButtonPill<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 0) { content }
            // Each button its own target, also in a List row (Browse, History).
            .buttonStyle(.borderless)
            .padding(.horizontal, 2)
            .frame(minHeight: 44)
            .background(Color.sumiSurface, in: Capsule())
            .overlay(Capsule().stroke(Color.sumiLine, lineWidth: 1))
    }
}

/// A symbol in a header's pill, with the whole square to tap.
struct NobuPillIcon: View {
    let systemImage: String

    var body: some View {
        NobuSymbol(systemName: systemImage, size: 20)
            .foregroundStyle(Color.sumiInk)
            // 44 points, the smallest target the system asks for.
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// A word in a header's pill, such as Done.
struct NobuPillText: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(SumiFont.button)
            .foregroundStyle(Color.sumiInk)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// The search field under a tab's header, with room at its end for a button such as the filters.
struct NobuSearchField<Accessory: View>: View {
    private let prompt: Text
    @Binding private var text: String
    private let onSubmit: () -> Void
    private let accessory: Accessory
    private let hasAccessory: Bool

    init(_ prompt: Text, text: Binding<String>, @ViewBuilder accessory: () -> Accessory, onSubmit: @escaping () -> Void = {}) {
        self.prompt = prompt
        _text = text
        self.onSubmit = onSubmit
        self.accessory = accessory()
        hasAccessory = true
    }

    var body: some View {
        HStack(spacing: 8) {
            NobuSymbol(systemName: "magnifyingglass", size: 18)
                .foregroundStyle(Color.sumiInkSoft)
            TextField(text: $text, prompt: prompt) { prompt }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit(onSubmit)
                .font(SumiFont.text(16))
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 32, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear"))
            }
            if hasAccessory {
                accessory
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, hasAccessory ? 4 : 8)
        .frame(minHeight: 48)
        .background(Color.sumiSurface, in: Capsule())
        .overlay(Capsule().stroke(Color.sumiLine, lineWidth: 1))
        .padding(.horizontal, 16)
    }
}

extension NobuSearchField where Accessory == EmptyView {
    init(_ prompt: Text, text: Binding<String>, onSubmit: @escaping () -> Void = {}) {
        self.prompt = prompt
        _text = text
        self.onSubmit = onSubmit
        accessory = EmptyView()
        hasAccessory = false
    }
}

/// A button inside a search field's end, behind a thin divider: the filters, mostly.
struct NobuSearchFieldButton: View {
    let label: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(Color.sumiLine)
                .frame(width: 1, height: 20)
                .accessibilityHidden(true)
            Button(action: action) {
                NobuSymbol(systemName: systemImage, size: 20)
                    .foregroundStyle(Color.sumiInk)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(Text(label))
        }
    }
}

extension View {
    /// Liquid Glass on iOS 26, and a frosted material with a hairline edge before it: for controls
    /// that float over content, such as a header's buttons.
    @ViewBuilder
    func nobuGlass<S: Shape>(in shape: S, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(interactive ? Glass.regular.interactive() : Glass.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.1), lineWidth: 0.5))
        }
    }

    /// A tab's first screen: `NobuTabHeader` takes the navigation bar's place. The title still names
    /// the back button of screens pushed on top.
    func nobuTabRoot(_ title: Text) -> some View {
        navigationTitle(title)
            .toolbar(.hidden, for: .navigationBar)
    }
}

/// A filter chip, filled with the accent while it is on.
struct NobuChip: View {
    let title: String
    var systemImage: String?
    var isOn = false
    /// Shows a chevron: the chip opens a menu.
    var opensMenu = false

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                NobuSymbol(systemName: systemImage, size: 16)
            }
            Text(title)
            if opensMenu {
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
        }
        .font(SumiFont.text(14, weight: .medium, relativeTo: .subheadline))
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        // On: ink, as Sumi keeps the seal red for the main action.
        .background(isOn ? Color.sumiInk : Color.sumiSurface, in: Capsule())
        .overlay(Capsule().stroke(isOn ? Color.sumiInk : Color.sumiLine, lineWidth: 1))
        .foregroundStyle(isOn ? Color.sumiPaper : Color.sumiInk)
        .contentShape(Capsule())
    }
}

/// A section's title over covers or rows, with a count or a link at its end.
struct NobuSectionTitle<Trailing: View>: View {
    private let title: Text
    private let trailing: Trailing

    init(_ title: Text, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            title
                .font(SumiFont.section)
                .foregroundStyle(Color.sumiInk)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
                .font(SumiFont.caption)
                .foregroundStyle(Color.sumiInkSoft)
        }
        .padding(.horizontal, 20)
    }
}

extension NobuSectionTitle where Trailing == EmptyView {
    init(_ title: Text) {
        self.init(title) { EmptyView() }
    }
}

/// An icon over a short label, one of a row of actions.
struct NobuActionTile: View {
    let title: LocalizedStringKey
    let systemImage: String
    var tint: Color = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                NobuSymbol(systemName: systemImage, size: 22)
                    .frame(height: 24)
                Text(title)
                    .font(SumiFont.text(12, weight: .semibold, relativeTo: .caption))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(tint == .primary ? Color.sumiInk : tint)
            .frame(maxWidth: .infinity, minHeight: 66)
            .padding(.horizontal, 4)
            .sumiCard(cornerRadius: 18)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// A count on a cover or a row: unread chapters, or downloads.
struct NobuCountBadge: View {
    let count: Int
    var fill: Color = .nobuAccent
    var foreground: Color = .nobuOnAccent

    var body: some View {
        Text(verbatim: "\(count)")
            .font(SumiFont.text(12, weight: .bold, relativeTo: .caption))
            .monospacedDigit()
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .frame(minWidth: 22, minHeight: 22)
            .background(fill, in: Capsule())
    }
}

/// A rounded square holding a white symbol, as in the system's Settings.
struct NobuIconTile: View {
    let systemImage: String
    let color: Color
    var size: CGFloat = 29

    var body: some View {
        // Sumi draws every tile in ink on the raised paper, so rows read as one list; `color` is
        // kept for call sites and older looks.
        NobuSymbol(systemName: systemImage, size: size * 0.56)
            .foregroundStyle(Color.sumiInk)
            .frame(width: size, height: size)
            .background(Color.sumiRaised, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A Settings row's label: a colored icon tile and the title.
struct NobuSettingsLabel: View {
    let title: LocalizedStringKey
    let systemImage: String
    let color: Color

    var body: some View {
        Label {
            Text(title)
        } icon: {
            NobuIconTile(systemImage: systemImage, color: color)
        }
    }
}

/// A source's tile: its first letter on a color picked from its name, the same each time.
struct NobuSourceTile: View {
    let name: String
    var size: CGFloat = 40

    private static let colors: [Color] = [
        Color(red: 0.78, green: 0.22, blue: 0.12), Color(red: 0.23, green: 0.30, blue: 0.75), Color(red: 0.12, green: 0.48, blue: 0.36),
        Color(red: 0.48, green: 0.23, blue: 0.55), Color(red: 0.54, green: 0.37, blue: 0.06), Color(red: 0.12, green: 0.37, blue: 0.42),
        Color(red: 0.70, green: 0.23, blue: 0.28), Color(red: 0.23, green: 0.23, blue: 0.27)
    ]

    private var color: Color {
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return Self.colors[sum % Self.colors.count]
    }

    var body: some View {
        Text(verbatim: name.first.map { String($0).uppercased() } ?? "?")
            .font(SumiFont.display(size * 0.42, relativeTo: .headline))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}
