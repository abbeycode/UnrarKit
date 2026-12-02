// swift-tools-version: 6.2
import PackageDescription

// Match the Xcode target's source list. UnRAR includes some .cpp files from
// other translation units, so compiling the entire directory would duplicate them.
let unrarSources = [
    "archive", "arcread", "blake2s", "cmddata", "consio", "crc", "crypt",
    "encname", "errhnd", "extinfo", "extract", "filcreat", "file",
    "filestr", "find", "getbits", "global", "hash", "headers",
    "match", "options", "pathfn", "qopen", "rar", "rarvm", "rawread",
    "rdwrfn", "recvol", "resource", "rijndael", "rs", "rs16", "scantree",
    "secpassword", "sha1", "sha256", "smallfn", "strfn", "strlist", "system",
    "threadpool", "timefn", "ui", "unicode", "unpack", "volume"
].map { "unrar/\($0).cpp" } + ["URKFileFunctions.cpp", "URKFileHeader.cpp", "URKThreadErrorHandler.cpp"]

let unrarSettings: [CXXSetting] = [
    .define("SILENT"), .define("RARDLL"),
    .define("ErrHandler", to: "(*URKThreadErrorHandler())")
]

let package = Package(
    name: "UnrarKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v12), .iOS(.v15), .macCatalyst(.v15), .visionOS(.v1)],
    products: [
        .library(name: "UnrarKit", targets: ["UnrarKit"])
    ],
    targets: [
        .target(
            name: "CUnrar",
            path: "Libraries",
            sources: unrarSources,
            publicHeadersPath: ".",
            cxxSettings: unrarSettings + [.disableWarning("everything")]
        ),
        // Sources/UnrarKit links to the Xcode framework's sources and resources.
        .target(
            name: "UnrarKit",
            dependencies: ["CUnrar"],
            exclude: ["Resources/UnrarKit-Info.plist", "Resources/UnrarKitResources-Info.plist"],
            sources: ["Classes"],
            resources: [.process("Resources")],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("Classes"),
                .headerSearchPath("Classes/Categories"),
                .headerSearchPath("Libraries/unrar")
            ],
            cxxSettings: unrarSettings,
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
