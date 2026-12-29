import Foundation
import KulvarFIT
import KulvarModel
import Testing

@Suite struct GPXTests {
    private let time = Date(timeIntervalSince1970: 1_760_000_000)

    @Test func writesPositionsReadingsAndASafeName() throws {
        let track = Track(samples: [
            .init(time: time, latitude: 41.5, longitude: 29.25, altitude: 12.34, heartRate: 140, cadence: 85, power: 210),
            .init(time: time + 1, heartRate: 141),
        ])
        let data = try #require(GPXWriter.data(for: track, name: "Hills & <friends>", sport: .ride))
        let text = String(decoding: data, as: UTF8.self)
        #expect(XMLParser(data: data).parse())
        #expect(text.contains("lat=\"41.5000000\" lon=\"29.2500000\""))
        #expect(text.contains("<ele>12.3</ele><time>2025-10-09T08:53:20Z</time>"))
        #expect(text.contains("<gpxtpx:hr>140</gpxtpx:hr>") && text.contains("<power>210</power>"))
        #expect(text.contains("<name>Hills &amp; &lt;friends&gt;</name><type>cycling</type>"))
        #expect(text.components(separatedBy: "<trkpt").count == 2, "samples without a position are left out")
    }

    @Test func aPoolSwimHasNoGPX() {
        #expect(GPXWriter.data(for: Track(samples: [.init(time: time)]), name: "", sport: .swim) == nil)
    }
}
