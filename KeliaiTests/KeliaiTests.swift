import XCTest
@testable import Keliai

final class KeliaiTests: XCTestCase {
    // MARK: - AppModel.isOlder

    @MainActor
    func testIsOlderComparesNumerically() {
        XCTAssertTrue(AppModel.isOlder("1.2", than: "1.10"))
        XCTAssertFalse(AppModel.isOlder("1.10", than: "1.2"))
        XCTAssertTrue(AppModel.isOlder("1.9.9", than: "2.0"))
        XCTAssertFalse(AppModel.isOlder("2.0", than: "1.9.9"))
    }

    @MainActor
    func testIsOlderTreatsMissingComponentsAsZero() {
        XCTAssertFalse(AppModel.isOlder("1.0", than: "1.0.0"))
        XCTAssertFalse(AppModel.isOlder("1.0.0", than: "1"))
        XCTAssertTrue(AppModel.isOlder("1", than: "1.0.1"))
        XCTAssertFalse(AppModel.isOlder("1.0.1", than: "1"))
    }

    @MainActor
    func testIsOlderSameVersionIsNotOlder() {
        XCTAssertFalse(AppModel.isOlder("1.2.3", than: "1.2.3"))
    }

    // MARK: - ServerEnvironment.custom

    func testCustomAddsHttpsToBareHost() {
        let env = ServerEnvironment.custom("  saka.app-dev.tkeliai.lt ")
        XCTAssertEqual(env?.id, "custom")
        XCTAssertEqual(env?.title, "saka.app-dev.tkeliai.lt")
        XCTAssertEqual(env?.url.absoluteString, "https://saka.app-dev.tkeliai.lt")
    }

    func testCustomKeepsOnlyHost() {
        let env = ServerEnvironment.custom("https://example.tkeliai.lt/m/zmones?x=1")
        XCTAssertEqual(env?.url.absoluteString, "https://example.tkeliai.lt")
        XCTAssertEqual(env?.host, "example.tkeliai.lt")
    }

    func testCustomRejectsNonHttps() {
        XCTAssertNil(ServerEnvironment.custom("http://example.tkeliai.lt"))
        XCTAssertNil(ServerEnvironment.custom("ftp://example.tkeliai.lt"))
    }

    func testCustomRejectsHostWithoutDot() {
        XCTAssertNil(ServerEnvironment.custom("localhost"))
        XCTAssertNil(ServerEnvironment.custom("https://localhost"))
        XCTAssertNil(ServerEnvironment.custom(""))
    }

    func testKnownServersAreHttps() {
        for env in ServerEnvironment.known {
            XCTAssertEqual(env.url.scheme, "https")
        }
    }
}
