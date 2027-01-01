import Foundation
import KulvarConnect
import KulvarDemo
import KulvarGarmin
import KulvarHealth
import KulvarPolar

/// Where a person's own things are kept.
struct PersonalPlace: Sendable {
    nonisolated(unsafe) var settings: UserDefaults
    /// Beside the accounts, so that what was made by hand outlives each of them.
    var folder: URL

    static var standard: PersonalPlace {
        PersonalPlace(settings: .standard, folder: .applicationSupportDirectory.appending(path: "Kulvar"))
    }
}

/// Everything the app touches outside itself. Tests put their own in its place, so none can reach a person's keys,
/// settings or training.
struct Dependencies {
    var launch: LaunchOptions
    var place: PersonalPlace
    /// Nil when sessions are invented and nothing about them is remembered.
    var accounts: AccountFolders?
    var garminKeys: any KeyStore
    var polarKeys: PolarKeys
    var garmin: @Sendable (_ key: String) -> GarminClient
    var polar: @Sendable (PolarCredentials, PolarKeys) -> PolarClient
    /// Nil where there is no Apple Health for apps to read.
    var health: (@Sendable () -> any HealthReader)?
    var widgets: any WidgetOutput
    /// Nil in tests, which must not plan notifications.
    var reminders: RaceReminders?
    var cloud: CloudSync.Place
    /// Nil in tests and the demo, whose training is nobody's.
    var search: (any SearchOutput)?

    @MainActor static func standard(_ launch: LaunchOptions) -> Dependencies {
        let isInvented = launch.usesDemoServer || launch.startsInDemo
        let place = PersonalPlace.standard
        var garmin: @Sendable (String) -> GarminClient = { GarminClient(apiKey: $0, transport: URLSessionTransport()) }
        var polar: @Sendable (PolarCredentials, PolarKeys) -> PolarClient = { PolarClient($0, keys: $1, transport: URLSessionTransport()) }
        var health: (@Sendable () -> any HealthReader)?
        #if os(iOS)
            health = { HealthKitReader() }
        #endif
        if launch.usesDemoServer {
            garmin = { Session.demoClient(key: $0) }
            polar = { PolarClient($0, keys: $1, transport: DemoPolar(), pacing: .immediate) }
            if health != nil { health = { DemoHealth() } }
        }
        return Dependencies(
            launch: launch, place: place,
            accounts: isInvented ? nil : AccountFolders(place),
            garminKeys: isInvented ? InMemoryKeyStore() : KeychainKeyStore(),
            polarKeys: isInvented ? PolarKeys(InMemoryKeyStore()) : PolarKeys(),
            garmin: garmin, polar: polar,
            health: health, widgets: SystemWidgets(), reminders: RaceReminders(),
            cloud: launch.usesDemoCloud ? .folder(.temporaryDirectory.appending(path: "DemoCloud-\(UUID().uuidString)")) : .container,
            search: isInvented ? nil : SystemSearch())
    }
}
