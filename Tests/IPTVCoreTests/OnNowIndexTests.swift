import XCTest
@testable import IPTVCore

final class OnNowIndexTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    private let channels = [
        Channel(id: "0", name: "Sports", url: "u0", tvgId: "sports"),
        Channel(id: "1", name: "Movies", url: "u1", tvgId: "movies"),
        Channel(id: "2", name: "Name Match", url: "u2"),
        Channel(id: "3", name: "Football Without Guide", url: "u3"),
    ]

    private var index: OnNowIndex {
        func p(_ id: String, _ from: Double, _ title: String, _ desc: String? = nil) -> Programme {
            Programme(channelId: id, start: t0.addingTimeInterval(from), stop: t0.addingTimeInterval(from + 3600),
                      title: title, description: desc)
        }
        return OnNowIndex(channels: channels, guide: EPGGuide(
            programmes: [
                "sports": [p("sports", 0, "Match Night", "Live football from Madrid"), p("sports", 3600, "Tennis")],
                "movies": [p("movies", 0, "Café Society")],
                "named": [p("named", 0, "Football Tonight")],
            ],
            displayNames: ["namematch": "named"]))
    }

    private func ids(_ query: String, after seconds: Double = 60) -> [String] {
        index.channels(matching: query, at: t0.addingTimeInterval(seconds)).map(\.id)
    }

    func testTitleMatchesComeBeforeDescriptionMatches() { XCTAssertEqual(ids("football"), ["2", "0"]) }
    func testIgnoresCaseAndAccents() { XCTAssertEqual(ids("CAFE"), ["1"]) }
    func testAllWordsMustMatch() {
        XCTAssertEqual(ids("night madrid"), ["0"])
        XCTAssertEqual(ids("night paris"), [])
    }
    func testOnlyMatchesWhatIsOnNow() {
        XCTAssertEqual(ids("tennis"), [])
        XCTAssertEqual(ids("tennis", after: 3700), ["0"])
        XCTAssertEqual(ids("football", after: 3700), [])
    }
    func testBlankQueryAndMissingGuide() {
        XCTAssertEqual(ids("  "), [])
        XCTAssertFalse(index.isEmpty)
        XCTAssertTrue(OnNowIndex(channels: channels).isEmpty)
    }
}
