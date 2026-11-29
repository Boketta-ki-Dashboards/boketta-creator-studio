import XCTest
@testable import CreatorStudio

final class SmokeTests: XCTestCase {
    func testHostAppLoads() {
        XCTAssertNotNil(Bundle.main.bundleIdentifier)
    }
}
