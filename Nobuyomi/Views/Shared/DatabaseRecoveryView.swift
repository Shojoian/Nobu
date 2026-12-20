import Combine
import SwiftUI

/// Opens the database before anything else starts, and says why when it can't be opened.
@MainActor
final class DatabaseGate: ObservableObject {
    /// Why the database couldn't be opened, or nil once it is open.
    @Published private(set) var failure: String?
    /// The folder the old database was moved to, after Start Over.
    @Published private(set) var setAsideFolder: URL?

    init() {
        tryOpen()
    }

    var isOpen: Bool { failure == nil }

    func tryOpen() {
        switch AppDatabase.open() {
        case .success:
            failure = nil
        case .failure(let error):
            failure = error.localizedDescription
        }
    }

    /// Moves the database that won't open aside and makes a new one.
    func startOver() {
        do {
            setAsideFolder = try AppDatabase.setAside()
            tryOpen()
        } catch {
            failure = error.localizedDescription
        }
    }
}

/// Shown in place of the app while its database can't be opened, so a damaged or full store no longer
/// stops the app at launch.
struct DatabaseRecoveryView: View {
    @ObservedObject var gate: DatabaseGate
    @State private var confirmsStartOver = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "externaldrive.badge.exclamationmark")
                    .font(.largeTitle)
                    .imageScale(.large)
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                    .padding(.top, 48)

                Text("Nobuyomi Couldn’t Open Its Database")
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                Text("This happens when the device is almost out of space, or when the database file is damaged. Your saved titles, history and backups are kept in other files.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                if let failure = gate.failure {
                    Text(failure)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel(Text("Error: \(failure)"))
                }

                Button {
                    gate.tryOpen()
                } label: {
                    Text("Try Again")
                        .frame(maxWidth: .infinity)
                }
                .nobuProminentButtonStyle()

                Button(role: .destructive) {
                    confirmsStartOver = true
                } label: {
                    Text("Start Over with a New Database")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
        .confirmationDialog(
            Text("Start Over with a New Database?"),
            isPresented: $confirmsStartOver,
            titleVisibility: .visible
        ) {
            Button("Start Over", role: .destructive) {
                gate.startOver()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Settings and everything else kept in the database start over. The old file is moved to Files, in On My iPhone > Nobuyomi > Damaged Database. Your saved titles, history and backups stay, and you can restore a backup in Settings > Backup.")
        }
    }
}
