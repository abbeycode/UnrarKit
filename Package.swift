// swift-tools-version: 6.2
import Foundation
import PackageDescription

// Read only local Git metadata. A cached SwiftPM upgrade can fetch the
// commit into checkouts/ while keeping the new tag only in repositories/.
func git(_ directory: String, _ arguments: [String]) -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    process.arguments = ["-C", directory] + arguments
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return "" }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : ""
}

func packageVersion() -> (tag: String, build: String) {
    let directory = Context.packageDirectory
    let development = ("development", "0")
    // A vendored source copy can inherit the enclosing project's Git context.
    guard FileManager.default.fileExists(atPath: directory + "/.git"),
          let info = Context.gitInformation else { return development }

    var repositories = [directory]
    let checkouts = URL(fileURLWithPath: directory).deletingLastPathComponent()
    if checkouts.lastPathComponent == "checkouts" {
        let backing = git(directory, ["config", "--get", "remote.origin.url"])
            .trimmingCharacters(in: .newlines)
        let storage = checkouts.deletingLastPathComponent().appendingPathComponent("repositories")
        let parent = URL(fileURLWithPath: backing).deletingLastPathComponent()
        if backing.hasPrefix("/"), parent.standardizedFileURL.path == storage.standardizedFileURL.path {
            repositories.append(backing)
        }
    }

    let releasePattern = #"^[0-9]+\.[0-9]+(?:\.[0-9]+)?(?:-beta[0-9]*)?$"#
    var releases = [String: String]()
    if let tag = info.currentTag, tag.range(of: releasePattern, options: .regularExpression) != nil {
        releases[tag] = "0"
    }
    for repository in repositories {
        let refs = git(repository, ["-c", "trailer.separators=:", "for-each-ref", "--points-at", info.currentCommit,
                                    "--format=%(refname:strip=2)%09%(trailers:key=UnrarKit-Build,valueonly,separator=%2c)",
                                    "refs/tags"])
        for line in refs.split(separator: "\n") {
            let fields = line.components(separatedBy: "\t")
            guard fields.count == 2, fields[0].range(of: releasePattern, options: .regularExpression) != nil else { continue }
            releases[fields[0]] = fields[1].range(of: #"^[1-9][0-9]*$"#, options: .regularExpression) != nil ? fields[1] : "0"
        }
    }
    guard releases.count == 1, let release = releases.first else { return development }
    return (release.key, release.value)
}

let version = packageVersion()

// Match the Xcode target's source list. UnRAR includes some .cpp files from
// other translation units, so compiling the entire directory would duplicate them.
let unrarSources = [
    "archive", "arcread", "blake2s", "cmddata", "consio", "crypt",
    "encname", "errhnd", "extinfo", "extract", "filcreat", "file",
    "filestr", "find", "getbits", "hash", "headers", "largepage",
    "match", "options", "pathfn", "qopen", "rarvm", "rawread", "rdwrfn",
    "rijndael", "scantree", "secpassword", "sha1", "sha256", "smallfn",
    "strfn", "strlist", "system", "timefn", "ui", "unicode", "unpack", "volume"
].map { "unrar/\($0).cpp" } + ["URKCRC.cpp", "URKFileFunctions.cpp", "URKFileHeader.cpp", "URKThreadErrorHandler.cpp"]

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
                .define("URK_RELEASE", to: version.tag),
                .define("URK_BUILD", to: version.build),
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
