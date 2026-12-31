import Foundation

/// Switches the end-to-end tests and the screenshot script use. Plain launches have neither.
struct LaunchOptions {
    /// Connect to the demo server and keep the key in memory, so a test never touches real data.
    var usesDemoServer: Bool
    /// Skip the key screen and open the demo right away.
    var startsInDemo: Bool

    /// Offer iCloud with a folder in its place, so that a test needs no account.
    var usesDemoCloud: Bool

    /// Start the demo with recovery and weight turned on.
    var showsDemoBody: Bool

    static var current: LaunchOptions {
        let arguments = ProcessInfo.processInfo.arguments
        return LaunchOptions(
            usesDemoServer: arguments.contains("-demo-server"), startsInDemo: arguments.contains("-demo"),
            usesDemoCloud: arguments.contains("-demo-cloud"), showsDemoBody: arguments.contains("-demo-body"))
    }
}
