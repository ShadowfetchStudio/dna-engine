import SwiftUI

struct PrivateWorkspaceSettingsView: View {
    @EnvironmentObject private var engine: DNAEngine
    @AppStorage("workspace.autoClearMinutes") private var autoClearMinutes = 15

    private let timeoutOptions = [0, 5, 15, 30, 60]

    var body: some View {
        Form {
            Section("Private workspace") {
                LabeledContent("Product", value: "DNA Engine \(ProductMetadata.displayVersion)")
                LabeledContent("Current mode", value: engine.workspaceMode?.title ?? "No genome in memory")
                LabeledContent("Saved format", value: "AES-256-GCM + This-Device-Only Keychain key")

                Picker("Clear genome from memory after inactivity", selection: $autoClearMinutes) {
                    ForEach(timeoutOptions, id: \.self) { minutes in
                        Text(minutes == 0 ? "Never" : "\(minutes) minutes").tag(minutes)
                    }
                }

                Text("Auto-clear releases results from memory. An encrypted workspace can be reopened on this Mac. The app excludes its workspace folder from system backups.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Session controls") {
                HStack {
                    Button("Clear Session from Memory") {
                        engine.clearSessionFromMemory()
                    }
                    .disabled(engine.report == nil || engine.isWorking)

                    Button("Reload Encrypted Workspace") {
                        engine.reloadEncryptedWorkspace()
                    }
                    .disabled(engine.report != nil || engine.isWorking || !FileManager.default.fileExists(atPath: AppPaths.privateVault.path))
                }
            }

            Section("Product boundary") {
                Text("Analysis runs inside a macOS sandbox with network connections disabled. Erase covers the current app workspace. Original imports, earlier backups and copies you move elsewhere are yours to manage.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 390)
        .padding(12)
    }
}
