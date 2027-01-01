import SwiftUI

#if os(macOS)
    /// A window of its own, with one subject at a time and room to read it.
    struct SettingsView: View {
        static let windowID = "settings"

        @Environment(CloudSync.self) private var cloud
        @Environment(Backup.self) private var backup
        @Environment(AIAccess.self) private var aiAccess
        @State private var pane: Pane? = .general

        private enum Pane: String, CaseIterable, Identifiable {
            case general, training, ai, backup, updates

            // The list selects by this, so it has to be of the type of `pane`.
            var id: Self { self }

            var title: LocalizedStringResource {
                switch self {
                case .general: "General"
                case .training: "Training data"
                case .ai: "AI apps"
                case .backup: "Backup and iCloud"
                case .updates: "Updates"
                }
            }

            var symbol: String {
                switch self {
                case .general: "gearshape"
                case .training: "figure.run"
                case .ai: "sparkles"
                case .backup: "externaldrive"
                case .updates: "arrow.down.circle"
                }
            }
        }

        var body: some View {
            NavigationSplitView {
                List(Pane.allCases, selection: $pane) { pane in
                    Label {
                        Text(pane.title)
                    } icon: {
                        Image(systemName: pane.symbol)
                    }
                    .padding(.vertical, 3)
                    .accessibilityIdentifier("settings-\(pane.rawValue)")
                }
                .toolbar(removing: .sidebarToggle)
                .frame(minWidth: 210)
                .navigationSplitViewColumnWidth(min: 210, ideal: 220, max: 280)
            } detail: {
                let pane = pane ?? .general
                Form { sections(pane) }
                    .formStyle(.grouped)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .navigationTitle(Text(pane.title))
                    // Every subject starts at its top.
                    .id(pane)
            }
            .frame(minWidth: 720, minHeight: 460)
        }

        @ViewBuilder private func sections(_ pane: Pane) -> some View {
            switch pane {
            case .general:
                LanguageSection()
                AppearanceSection()
                AboutSection()
            case .training:
                SourceSection()
                SwitchSourceSection()
                SyncSection()
                BodySection()
            case .ai: AISection(access: aiAccess)
            case .backup:
                CloudSection(cloud: cloud)
                TransferSection()
                BackupSection(backup: backup)
            case .updates: UpdateSection()
            }
        }
    }
#else
    struct SettingsView: View {
        @Environment(CloudSync.self) private var cloud

        var body: some View {
            Form {
                LanguageSection()
                AppearanceSection()
                SyncSection()
                SourceSection()
                SwitchSourceSection()
                BodySection()
                CloudSection(cloud: cloud)
                TransferSection()
                AboutSection()
            }
            .formStyle(.grouped)
        }
    }
#endif
