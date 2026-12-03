"""Generate each native target's Info.plist input and framework version constants."""
import os
from pathlib import Path
import re
import shlex

from release import marketing_version, metadata


def carthage_version(root):
    checkouts = root.parent
    if checkouts.name != "Checkouts" or checkouts.parent.name != "Carthage":
        return None
    resolved = checkouts.parent.parent / "Cartfile.resolved"
    if not resolved.is_file():
        return None
    for line in resolved.read_text().splitlines():
        fields = shlex.split(line, comments=True)
        if len(fields) != 3 or fields[0] not in ("git", "github"):
            continue
        dependency = re.split(r"[/:]", fields[1].rstrip("/"))[-1]
        if re.sub(r"\.git$", "", dependency) != root.name:
            continue
        tag = fields[2]
        version = marketing_version(tag)
        if not version:
            return None
        # --use-submodules keeps a Git checkout. Ordinary bootstrap exports
        # the files and retains the annotated tag in Carthage's bare cache.
        if (root / ".git").exists():
            _, build = metadata(tag, repository=root)
        else:
            caches = [Path.home() / "Library/Caches/org.carthage.CarthageKit", Path.home() / ".carthage"]
            for cache in caches:
                repository = cache / "dependencies" / root.name
                if repository.is_dir():
                    _, build = metadata(tag, repository=repository, verify_head=False)
                    break
            else:
                raise SystemExit(f"Missing Carthage Git cache for {root.name} at {tag}. Run carthage bootstrap.")
        return tag, version, build
    return None


def write_if_changed(path, contents):
    if not path.exists() or path.read_text() != contents:
        path.write_text(contents)


def main():
    root = Path(os.environ["SRCROOT"])
    template = Path(os.environ["SCRIPT_INPUT_FILE_2"]).read_text()
    release = os.environ["URK_RELEASE_VERSION"]
    build = os.environ["CURRENT_PROJECT_VERSION"]
    version = carthage_version(root)
    if version:
        release, marketing, build = version
        template = (template.replace("$(URK_RELEASE_VERSION)", release)
                            .replace("$(MARKETING_VERSION)", marketing)
                            .replace("$(CURRENT_PROJECT_VERSION)", build))
    write_if_changed(Path(os.environ["SCRIPT_OUTPUT_FILE_0"]), template)
    write_if_changed(Path(os.environ["SCRIPT_OUTPUT_FILE_1"]),
                     f"#define URK_BUILD {build}\n#define URK_RELEASE {release}\n")


if __name__ == "__main__":
    main()
