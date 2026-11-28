// swift-tools-version: 5.6
import PackageDescription

// Match the Xcode target's source list. UnRAR includes some .cpp files from
// other translation units, so compiling the entire directory would duplicate them.
let unrarSources = [
    "archive", "arcread", "blake2s", "cmddata", "consio", "crc", "crypt",
    "dll", "encname", "errhnd", "extinfo", "extract", "filcreat", "file",
    "filefn", "filestr", "find", "getbits", "global", "hash", "headers",
    "match", "options", "pathfn", "qopen", "rar", "rarvm", "rawread",
    "rdwrfn", "recvol", "resource", "rijndael", "rs", "rs16", "scantree",
    "secpassword", "sha1", "sha256", "smallfn", "strfn", "strlist", "system",
    "threadpool", "timefn", "ui", "unicode", "unpack", "volume"
].map { "Libraries/unrar/\($0).cpp" }

let package = Package(
    name: "UnrarKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v10_15), .iOS(.v14)],
    products: [
        .library(name: "UnrarKit", targets: ["UnrarKit"])
    ],
    targets: [
        // Sources/UnrarKit links to the same files as the framework and pod.
        .target(
            name: "UnrarKit",
            exclude: ["Resources/UnrarKit-Info.plist", "Resources/UnrarKitResources-Info.plist"],
            sources: ["Classes"] + unrarSources,
            resources: [.process("Resources")],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("Classes"),
                .headerSearchPath("Classes/Categories"),
                .headerSearchPath("Libraries/unrar")
            ],
            cxxSettings: [.define("SILENT"), .define("RARDLL")],
            linkerSettings: [.linkedLibrary("z"), .linkedLibrary("c++")]
        ),
        .testTarget(
            name: "SwiftPackageTests",
            dependencies: ["UnrarKit"],
            resources: [.copy("Greeting.rar")]
        )
    ],
    cxxLanguageStandard: .gnucxx14
)
