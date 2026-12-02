"""Select an available Vision Pro simulator for local and CI test runs."""

import json
import os
import subprocess
import sys

destination = os.environ.get("VISIONOS_TEST_DESTINATION")
if destination:
    print(destination)
    sys.exit(0)

# Xcode can match multiple Vision Pro models by name even with OS=latest.
inventory = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
devices = json.loads(inventory)["devices"]
prefix = "com.apple.CoreSimulator.SimRuntime.xrOS-"
runtimes = [runtime for runtime in devices if runtime.startswith(prefix) and devices[runtime]]
if not runtimes:
    sys.exit("Install a visionOS simulator or set VISIONOS_TEST_DESTINATION.")

latest = max(runtimes, key=lambda runtime: tuple(map(int, runtime[len(prefix):].split("-"))))
print(f"platform=visionOS Simulator,id={devices[latest][0]['udid']}")
