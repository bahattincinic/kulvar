#if os(macOS)
    import SwiftUI

    /// Turning access on, and what to paste where.
    struct AISection: View {
        var access: AIAccess
        @State private var assistant = Assistant.claude
        @State private var asksToRenew = false
        @State private var copied: String?

        var body: some View {
            Section("AI apps") {
                Toggle("Let AI apps read my training", isOn: isOn).accessibilityIdentifier("ai-access")
                if access.isOn {
                    if Bundle.main.isInstalled {
                        setup
                    } else {
                        Label(
                            "Move Kulvar to the Applications folder first, so AI apps can find it.",
                            systemImage: "exclamationmark.triangle.fill")
                    }
                    HStack {
                        Button("Create a new key…") { asksToRenew = true }.accessibilityIdentifier("ai-new-key")
                        Spacer()
                    }
                }
                Text(
                    "The app you connect sends what it reads to its own AI service: activities with their names and places, heart rate, power, goals and races. Map positions are never shared, and nothing can be changed."
                )
                .settingsNote()
            }
            .confirmationDialog("Create a new key?", isPresented: $asksToRenew, titleVisibility: .visible) {
                Button("Create a new key", role: .destructive) { access.renewKey() }
            } message: {
                Text("Every AI app you have connected stops working until you set it up again.")
            }
        }

        private var isOn: Binding<Bool> {
            Binding(get: { access.isOn }, set: { isOn in Task { await access.setOn(isOn) } })
        }

        @ViewBuilder private var setup: some View {
            Picker("Connect", selection: $assistant) {
                ForEach(Assistant.allCases) { Text(verbatim: $0.name).tag($0) }
                Divider()
                Text("Another app").tag(Assistant.other)
            }
            .accessibilityIdentifier("ai-assistant")
            Text(assistant.steps)
            if assistant == .other {
                snippet(AIAccess.address, shown: AIAccess.address, id: "address")
                snippet("Authorization: Bearer \(access.key)", shown: "Authorization: Bearer \(hiddenKey)", id: "header")
                if access.status == .portTaken {
                    Label(
                        "Another program is using this address. Quit it and open Kulvar again.",
                        systemImage: "exclamationmark.triangle.fill")
                }
            } else {
                let program = Bundle.main.executablePath ?? ""
                snippet(
                    assistant.setup(program: program, key: access.key),
                    shown: assistant.setup(program: program, key: hiddenKey), id: "setup")
            }
        }

        private var hiddenKey: String { "\(access.key.prefix(11))…" }

        private func snippet(_ text: String, shown: String, id: String) -> some View {
            HStack(alignment: .top) {
                Text(verbatim: shown)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.disabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("ai-\(id)")
                Button(copied == text ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = text
                }
                .accessibilityIdentifier("ai-copy-\(id)")
            }
        }
    }

    /// The assistants Kulvar has instructions for.
    private enum Assistant: String, Identifiable {
        case claude, claudeCode, codex, copilot, cursor, other

        static let allCases = [claude, claudeCode, codex, copilot, cursor]
        var id: String { rawValue }

        var name: String {
            switch self {
            case .claude: "Claude"
            case .claudeCode: "Claude Code"
            case .codex: "Codex"
            case .copilot: "GitHub Copilot (VS Code)"
            case .cursor: "Cursor"
            case .other: ""
            }
        }

        var steps: LocalizedStringResource {
            switch self {
            case .claude: "In Claude, open Settings, Developer, Edit Config. Add this to the file, then quit and reopen Claude."
            case .claudeCode, .codex: "Run this once in Terminal."
            case .copilot: "In VS Code, run “MCP: Open User Configuration” from the Command Palette and add this to the file."
            case .cursor: "In Cursor, open Settings, MCP, and add this to the file it opens."
            case .other: "For apps that connect to an MCP server by address. Kulvar has to be open."
            }
        }

        func setup(program: String, key: String) -> String {
            let variable = AssistantProcess.keyVariable
            switch self {
            case .claudeCode:
                return "claude mcp add kulvar --scope user -e \(variable)=\(key) -- \(shell(program)) \(AssistantProcess.argument)"
            case .codex:
                return "codex mcp add kulvar --env \(variable)=\(key) -- \(shell(program)) \(AssistantProcess.argument)"
            default:
                return """
                    {
                      "\(self == .copilot ? "servers" : "mcpServers")": {
                        "kulvar": {
                          "command": "\(program)",
                          "args": ["\(AssistantProcess.argument)"],
                          "env": { "\(variable)": "\(key)" }
                        }
                      }
                    }
                    """
            }
        }

        private func shell(_ path: String) -> String { "'\(path.replacingOccurrences(of: "'", with: #"'\''"#))'" }
    }

    extension Bundle {
        /// Run from the disk image or straight from Downloads, macOS gives the app a path that is gone tomorrow.
        fileprivate var isInstalled: Bool {
            !bundlePath.hasPrefix("/Volumes/") && !bundlePath.contains("/AppTranslocation/")
        }
    }
#endif
