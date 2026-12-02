import UnrarKit
import XCTest

final class SwiftPackageTests: XCTestCase {
    func testPrivacyManifestInLibraryBundle() throws {
        let libraryURL = Bundle.module.bundleURL.deletingLastPathComponent()
            .appendingPathComponent("UnrarKit_UnrarKit.bundle")
        let library = try XCTUnwrap(Bundle(url: libraryURL))
        let url = try XCTUnwrap(library.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try NSDictionary(contentsOf: url, error: ())
        XCTAssertEqual(manifest["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual(manifest["NSPrivacyCollectedDataTypes"] as? [String], [])

        let apis = try XCTUnwrap(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let timestamps = try XCTUnwrap(apis.first {
            $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryFileTimestamp"
        })
        let reasons = try XCTUnwrap(timestamps["NSPrivacyAccessedAPITypeReasons"] as? [String])
        XCTAssertEqual(Set(reasons), ["C617.1", "3B52.1"])
    }

    func testReadArchiveFromSwift() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Greeting", withExtension: "rar"))
        let archive = try URKArchive(url: url)

        let files = try archive.listFileInfo()
        XCTAssertEqual(files.map(\.filename), ["Café.txt"])
        let data = try archive.extractData(fromFile: "Café.txt")
        XCTAssertEqual(String(decoding: data, as: UTF8.self), String(repeating: "Hello from UnrarKit!\n", count: 32))
    }
}
