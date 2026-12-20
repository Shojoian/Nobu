import SwiftUI

/// The first screen of a new install: what Nobuyomi does, and where to start.
struct WelcomeView: View {
    /// Opens Browse, where repositories are added.
    let onAddRepository: () -> Void
    let onDone: () -> Void

    var body: some View {
        LaunchSheetLayout(
            title: Text("Welcome to Nobuyomi"),
            subtitle: Text("Manga, anime and novels from the sources you choose.")
        ) {
            FeatureRow(
                symbol: "books.vertical",
                title: Text("Read manga and novels"),
                detail: Text("Read page by page or scrolling, and download chapters to read offline.")
            )
            FeatureRow(
                symbol: "play.tv",
                title: Text("Watch anime"),
                detail: Text("Watch in the player or the swipe feed, with picture in picture.")
            )
            FeatureRow(
                symbol: "puzzlepiece.extension",
                title: Text("Add your sources"),
                detail: Text("Add a repository in Browse, then install the extensions you want.")
            )
            FeatureRow(
                symbol: "heart",
                title: Text("Keep a library"),
                detail: Text("Save titles, track your progress, and see new chapters and episodes in Updates.")
            )
        } buttons: {
            Button {
                onAddRepository()
            } label: {
                Text("Add a Repository")
                    .frame(maxWidth: .infinity)
            }
            .nobuProminentButtonStyle()
            .controlSize(.large)

            Button("Not Now", action: onDone)
                .controlSize(.large)
        }
    }
}

/// Shown once after an update: the changes since the version the person last opened.
struct WhatsNewView: View {
    let releases: [ReleaseNotes]
    let onDone: () -> Void

    var body: some View {
        LaunchSheetLayout(
            title: Text("What's New"),
            subtitle: Text("Nobuyomi \(AppVersion.marketing)")
        ) {
            ForEach(releases) { release in
                if releases.count > 1 {
                    Text("Version \(release.version)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(release.notes) { note in
                    FeatureRow(symbol: note.symbol, title: Text(note.title), detail: Text(note.detail))
                }
            }
        } buttons: {
            Button {
                onDone()
            } label: {
                Text("Continue")
                    .frame(maxWidth: .infinity)
            }
            .nobuProminentButtonStyle()
            .controlSize(.large)
        }
    }
}

/// The layout both launch screens share: a heading, rows that scroll, and buttons at the bottom.
private struct LaunchSheetLayout<Rows: View, Buttons: View>: View {
    let title: Text
    let subtitle: Text
    @ViewBuilder let rows: Rows
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 12) {
                        AppIconImage()
                        title
                            .font(.largeTitle.weight(.bold))
                            .multilineTextAlignment(.center)
                        subtitle
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 40)

                    VStack(alignment: .leading, spacing: 22) {
                        rows
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: 10) {
                buttons
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
            .frame(maxWidth: 560)
        }
    }
}

private struct FeatureRow: View {
    let symbol: String
    let title: Text
    let detail: Text

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.nobuAccent)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                title
                    .font(.headline)
                detail
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The app's own icon. Icon sets can't be loaded by name, so this reads the bundle's file.
private struct AppIconImage: View {
    var body: some View {
        if let image = UIImage(named: "AppIcon60x60") ?? UIImage(named: "AppIcon") {
            Image(uiImage: image)
                .resizable()
                .frame(width: 80, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}
