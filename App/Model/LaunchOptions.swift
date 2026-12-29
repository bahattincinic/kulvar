import Foundation

/// Switches the end-to-end tests and the screenshot script use. Plain launches have neither.
struct LaunchOptions {
    /// Connect to the demo server and keep the key in memory, so a test never touches real data.
    var usesDemoServer: Bool
    /// Skip the key screen and open the demo right away.
    var startsInDemo: Bool

    static var current: LaunchOptions {
        let arguments = ProcessInfo.processInfo.arguments
        return LaunchOptions(
            usesDemoServer: arguments.contains("-demo-server"), startsInDemo: arguments.contains("-demo"))
    }
}
