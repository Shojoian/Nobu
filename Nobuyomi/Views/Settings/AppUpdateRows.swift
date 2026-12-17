import SwiftUI

/// Settings > About: a newer release, and whether to look for one.
struct AppUpdateRows: View {
    @State private var updates = AppUpdateCheck.shared

    var body: some View {
        if let release = updates.available {
            Link(destination: release.page) {
                Label("Version \(release.version) is available", systemImage: "arrow.down.app")
            }
            Text("Update it from the source in the app you installed Nobuyomi with, such as LiveContainer, AltStore or SideStore.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        Toggle("Look for New Versions", isOn: $updates.isOn)
        Button {
            Task { await updates.check() }
        } label: {
            HStack {
                Text("Check Now")
                if updates.isChecking {
                    Spacer()
                    ProgressView()
                }
            }
        }
        .disabled(updates.isChecking)
        if let failure = updates.failure {
            Text(failure)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
