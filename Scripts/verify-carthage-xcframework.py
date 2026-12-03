"""Check the slices a Carthage consumer can select from UnrarKit.xcframework."""

import ctypes
import plistlib
import re
import subprocess
import sys
from pathlib import Path

bundle = Path(sys.argv[1])
settings = dict(line.split(" = ") for line in Path(sys.argv[2]).read_text().splitlines())
expected = {
    "AbbeyCodeReleaseVersion": settings["URK_RELEASE_VERSION"],
    "CFBundleShortVersionString": settings["MARKETING_VERSION"],
    "CFBundleVersion": settings["CURRENT_PROJECT_VERSION"],
}
with (bundle / "Info.plist").open("rb") as info:
    libraries = {
        (lib["SupportedPlatform"], lib.get("SupportedPlatformVariant", "")): lib
        for lib in plistlib.load(info)["AvailableLibraries"]
    }

required = {
    ("ios", ""): ("IOS", ["arm64"]),
    ("ios", "simulator"): ("IOSSIMULATOR", ["arm64", "x86_64"]),
    ("ios", "maccatalyst"): ("MACCATALYST", ["arm64", "x86_64"]),
    ("macos", ""): ("MACOS", ["arm64", "x86_64"]),
    ("xros", ""): ("VISIONOS", ["arm64"]),
    ("xros", "simulator"): ("VISIONOSSIMULATOR", ["arm64"]),
}
for platform, (macho_platform, architectures) in required.items():
    label = " ".join(part for part in platform if part)
    library = libraries.get(platform)
    if library is None:
        sys.exit(f"{bundle} is missing its {label} slice")
    advertised = set(library["SupportedArchitectures"])
    if not set(architectures).issubset(advertised):
        sys.exit(f"{label} must advertise {' and '.join(architectures)} in {bundle}/Info.plist")
    framework = bundle / library["LibraryIdentifier"] / library["LibraryPath"]
    resources = framework / "Resources" if macho_platform in ("MACOS", "MACCATALYST") else framework
    subprocess.run(["plutil", "-lint", resources / "PrivacyInfo.xcprivacy"], check=True)
    resource_bundle = resources / "UnrarKitResources.bundle"
    bundle_info = resource_bundle / "Contents/Info.plist"
    for info in [resources / "Info.plist", bundle_info if bundle_info.exists() else resource_bundle / "Info.plist"]:
        with info.open("rb") as stream:
            metadata = plistlib.load(stream)
        for key, value in expected.items():
            if metadata.get(key) != value:
                sys.exit(f"{info}: {key} is {metadata.get(key)!r}, expected {value!r}")
    binary = framework / "UnrarKit"
    if macho_platform == "MACOS":
        library_handle = ctypes.CDLL(str(binary.resolve()))
        release = expected["AbbeyCodeReleaseVersion"].encode()
        symbol = (ctypes.c_char * (len(release) + 1)).in_dll(library_handle, "UnrarKitVersionString")
        build = ctypes.c_double.in_dll(library_handle, "UnrarKitVersionNumber")
        if symbol.value != release or build.value != int(expected["CFBundleVersion"]):
            sys.exit(f"{binary} exports unexpected version symbols: {symbol.value!r} ({build.value})")
    imports = subprocess.check_output(["xcrun", "nm", "-arch", "all", "-u", binary], text=True)
    if "_statvfs" in imports.splitlines():
        sys.exit(f"{binary} imports the unused disk-space API statvfs")
    actual = subprocess.check_output(["xcrun", "lipo", "-archs", binary], text=True).split()
    if set(actual) != advertised:
        sys.exit(f"{binary} contains {' '.join(actual)}, but Info.plist lists {' '.join(sorted(advertised))}")
    # arm64 is shared by all slices. Check the Mach-O platform for each architecture.
    build_info = subprocess.check_output(["xcrun", "vtool", "-show-build", binary], text=True)
    platforms = re.findall(r"^\s*platform\s+(\S+)$", build_info, re.MULTILINE)
    if platforms != [macho_platform] * len(actual):
        sys.exit(f"{binary} declares {', '.join(platforms)} in its Mach-O headers, expected {macho_platform}")
    if platform[0] == "xros":
        minimum_versions = re.findall(r"^\s*minos\s+(\S+)$", build_info, re.MULTILINE)
        if minimum_versions != ["1.0"] * len(actual):
            sys.exit(f"{binary} must support visionOS 1.0, found {', '.join(minimum_versions)}")
