import XCTest
@testable import IPTVCore

final class M3UParserTests: XCTestCase {

    func testParsesExtendedM3U() {
        let text = """
        #EXTM3U url-tvg="http://example.com/guide.xml.gz,http://other/guide.xml"
        #EXTINF:-1 tvg-id="news.uk" tvg-name="News HD" tvg-logo="http://img/news.png" group-title="News",News, HD
        #EXTVLCOPT:http-user-agent=MyAgent/1.0
        #EXTVLCOPT:http-referrer=http://ref.example/
        http://streams.example/news/index.m3u8
        #EXTINF:-1,Plain channel
        #EXTGRP:Misc
        http://streams.example/plain.m3u8?token=abc

        http://streams.example/bare/stream.m3u8
        """
        let p = M3UParser.parse(text)
        XCTAssertEqual(p.epgURL, "http://example.com/guide.xml.gz")
        XCTAssertEqual(p.channels.count, 3)

        let news = p.channels[0]
        XCTAssertEqual(news.name, "News, HD")
        XCTAssertEqual(news.tvgId, "news.uk")
        XCTAssertEqual(news.tvgName, "News HD")
        XCTAssertEqual(news.logo, "http://img/news.png")
        XCTAssertEqual(news.group, "News")
        XCTAssertEqual(news.headers["User-Agent"], "MyAgent/1.0")
        XCTAssertEqual(news.headers["Referer"], "http://ref.example/")

        XCTAssertEqual(p.channels[1].name, "Plain channel")
        XCTAssertEqual(p.channels[1].group, "Misc")
        XCTAssertTrue(p.channels[1].headers.isEmpty)

        XCTAssertEqual(p.channels[2].name, "stream.m3u8")
        XCTAssertEqual(p.channels[2].group, "")
        XCTAssertEqual(p.groups, ["News", "Misc"])
    }

    func testCommaInsideQuotedAttributeIsNotTitleSeparator() {
        let p = M3UParser.parse("#EXTM3U\n#EXTINF:-1 group-title=\"A, B\",Real Name\nhttp://x/y.m3u8\n")
        XCTAssertEqual(p.channels.first?.name, "Real Name")
        XCTAssertEqual(p.channels.first?.group, "A, B")
    }

    func testHandlesBOMAndCRLF() {
        let p = M3UParser.parse("\u{FEFF}#EXTM3U\r\n#EXTINF:-1,One\r\nhttp://x/1.m3u8\r\n")
        XCTAssertEqual(p.channels.map(\.name), ["One"])
        XCTAssertEqual(p.channels.first?.url, "http://x/1.m3u8")
    }
}

final class XMLTVParserTests: XCTestCase {

    func testParseTime() {
        XCTAssertEqual(XMLTVParser.parseTime("20241213193000 +0100")?.timeIntervalSince1970, 1734114600)
        XCTAssertEqual(XMLTVParser.parseTime("20241213183000")?.timeIntervalSince1970, 1734114600)
        XCTAssertEqual(XMLTVParser.parseTime("202412131830 +0000")?.timeIntervalSince1970, 1734114600)
        XCTAssertEqual(XMLTVParser.parseTime("20241213133000 -0500")?.timeIntervalSince1970, 1734114600)
        XCTAssertNil(XMLTVParser.parseTime("garbage"))
    }

    func testParsesGuideAndMatchesChannels() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <tv>
          <channel id="news.uk"><display-name>News HD</display-name></channel>
          <channel id="movies.uk"><display-name lang="en">Movie Channel</display-name></channel>
          <programme start="20241213180000 +0000" stop="20241213190000 +0000" channel="news.uk">
            <title lang="en">Evening News</title><desc>Headlines &amp; weather</desc>
          </programme>
          <programme start="20241213190000 +0000" stop="20241213200000 +0000" channel="news.uk">
            <title>Late News</title>
          </programme>
          <programme start="20241210190000 +0000" stop="20241210200000 +0000" channel="news.uk">
            <title>Too old</title>
          </programme>
          <programme start="20241213180000 +0000" stop="20241213210000 +0000" channel="movies.uk">
            <title>A Film</title>
          </programme>
        </tv>
        """
        let now = XMLTVParser.parseTime("20241213183000 +0000")!
        let result = try XMLTVParser.parse(
            data: Data(xml.utf8), wantedIds: nil,
            window: now.addingTimeInterval(-3 * 3600)...now.addingTimeInterval(36 * 3600))
        let guide = EPGGuide(result)

        let news = Channel(id: "0", name: "Whatever", url: "u1", tvgId: "news.uk")
        let nn = guide.nowNext(for: news, at: now)
        XCTAssertEqual(nn.now?.title, "Evening News")
        XCTAssertEqual(nn.now?.description, "Headlines & weather")
        XCTAssertEqual(nn.next?.title, "Late News")
        XCTAssertEqual(guide.programmes(for: news).count, 2, "programme outside the window is dropped")
        XCTAssertEqual(nn.now?.progress(at: now) ?? 0, 0.5, accuracy: 0.001)

        // No tvg-id: matched by display name, ignoring case and punctuation.
        let movies = Channel(id: "1", name: "movie-channel", url: "u2")
        XCTAssertEqual(guide.nowNext(for: movies, at: now).now?.title, "A Film")
    }

    func testWantedIdsFilter() throws {
        let xml = """
        <tv><programme start="20241213180000" stop="20241213190000" channel="a"><title>A</title></programme>
        <programme start="20241213180000" stop="20241213190000" channel="b"><title>B</title></programme></tv>
        """
        let t = XMLTVParser.parseTime("20241213183000")!
        let r = try XMLTVParser.parse(data: Data(xml.utf8), wantedIds: ["b"], window: t...t.addingTimeInterval(60))
        XCTAssertEqual(Array(r.programmes.keys), ["b"])
    }
}
