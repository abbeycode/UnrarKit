import UnrarKit
import XCTest

final class SwiftPackageTests: XCTestCase {
    func testReadArchiveFromSwift() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Greeting", withExtension: "rar"))
        let archive = try URKArchive(url: url)

        let files = try archive.listFileInfo()
        XCTAssertEqual(files.map(\.filename), ["Café.txt"])
        let data = try archive.extractData(fromFile: "Café.txt")
        XCTAssertEqual(String(decoding: data, as: UTF8.self), String(repeating: "Hello from UnrarKit!\n", count: 32))
    }
}
