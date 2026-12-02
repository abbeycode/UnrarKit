"""Check the slices a Carthage consumer can select from UnrarKit.xcframework."""

import plistlib
import re
import subprocess
import sys
from pathlib import Path

bundle = Path(sys.argv[1])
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
}
for platform, (macho_platform, architectures) in required.items():
    label = " ".join(part for part in platform if part)
    library = libraries.get(platform)
    if library is None:
        sys.exit(f"{bundle} is missing its {label} slice")
    advertised = set(library["SupportedArchitectures"])
    if not set(architectures).issubset(advertised):
        sys.exit(f"{label} must advertise {' and '.join(architectures)} in {bundle}/Info.plist")
    binary = bundle / library["LibraryIdentifier"] / library["LibraryPath"] / "UnrarKit"
    actual = subprocess.check_output(["xcrun", "lipo", "-archs", binary], text=True).split()
    if set(actual) != advertised:
        sys.exit(f"{binary} contains {' '.join(actual)}, but Info.plist lists {' '.join(sorted(advertised))}")
    # arm64 is shared by all slices. Check the Mach-O platform for each architecture.
    build_info = subprocess.check_output(["xcrun", "vtool", "-show-build", binary], text=True)
    platforms = re.findall(r"^\s*platform\s+(\S+)$", build_info, re.MULTILINE)
    if platforms != [macho_platform] * len(actual):
        sys.exit(f"{binary} declares {', '.join(platforms)} in its Mach-O headers, expected {macho_platform}")
