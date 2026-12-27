import XCTest
@testable import IPTVCore

final class PlaybackErrorTests: XCTestCase {
    private func error(_ domain: String, _ code: Int, underlying: NSError? = nil) -> NSError {
        NSError(domain: domain, code: code, userInfo: underlying.map { [NSUnderlyingErrorKey: $0] } ?? [:])
    }

    func testBlockedHTTPIsNotReportedAsOffline() {
        let m = PlaybackError.message(for: error("kCFErrorDomainCFNetwork", -1022), url: "http://a.example/x.m3u8")
        XCTAssertTrue(m.contains("http://") && m.contains("-1022"), m)
        XCTAssertFalse(m.contains("offline") || m.contains("region"), m)
    }

    func testFindsReasonInsideWrappedError() {
        let wrapped = error("AVFoundationErrorDomain", -11800, underlying: error(NSURLErrorDomain, -1003))
        let m = PlaybackError.message(for: wrapped, url: "https://a.example/x.m3u8")
        XCTAssertTrue(m.contains("can't be found") && m.contains("-1003"), m)
    }

    func testUnsupportedFormatAndNetworkErrorPriority() {
        let url = "http://a.example/live.ts?token=1"
        XCTAssertTrue(PlaybackError.message(for: error("AVFoundationErrorDomain", -11828), url: url).contains("format"))
        XCTAssertTrue(PlaybackError.message(for: error(NSURLErrorDomain, -1009), url: url).contains("internet"))
    }

    func testUnknownAndMissingErrors() {
        XCTAssertTrue(PlaybackError.message(for: error("Other", 42), url: "https://a.example/x").contains("42"))
        XCTAssertTrue(PlaybackError.message(for: nil, url: "https://a.example/x").contains("no reason"))
    }
}
