"""Create annotated release tags and read their immutable build metadata."""
import argparse
import re
import subprocess
import sys

VERSION = r"([0-9]+)\.([0-9]+)(?:\.([0-9]+))?"
TRAILER = "UnrarKit-Build"


def marketing_version(tag, historical=False):
    suffix = r"(?:-(?:beta|RC)[0-9]*)?" if historical else r"(?:-beta[0-9]*)?"
    match = re.fullmatch(VERSION + suffix, tag)
    if match:
        return ".".join(str(int(part or 0)) for part in match.groups())


def swiftpm_version(tag):
    # A toolchain-specific tag can override a plain tag. A leading v and
    # SemVer build metadata also leave the resolved package version unchanged.
    match = re.fullmatch(r"v?([^+@]+)(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?"
                         r"(?:@swift-[0-9]+(?:\.[0-9]+){0,2})?", tag)
    if match:
        release = match[1]
        version = marketing_version(release)
        if version:
            return version, release.partition("-")[2]


def git(*args, repository=None):
    return subprocess.check_output(["git", *args], cwd=repository, text=True).rstrip("\n")


def create(tag, version, notes):
    # Peeled refs identify the commit behind an annotated tag. SwiftPM's
    # currentTag cannot distinguish two releases pointing to the same commit.
    refs = git("ls-remote", "--tags", "origin")
    tags = set()
    head = git("rev-parse", "HEAD")
    for line in refs.splitlines():
        oid, name = line.split("\trefs/tags/")
        name = name[:-3] if name.endswith("^{}") else name
        tags.add(name)
        if oid == head and marketing_version(name):
            sys.exit(f"SwiftPM needs one release tag per commit. HEAD already has release tag {name} on origin.")
    requested = swiftpm_version(tag)
    for name in tags:
        if swiftpm_version(name) == requested:
            sys.exit(f"Release tag {name} on origin already represents the SwiftPM version requested by {tag}")
    build = 1 + sum(marketing_version(name, historical=True) == version for name in tags)
    if not notes.strip() or re.search(rf"^{TRAILER}:", notes, re.I | re.M):
        sys.exit(f"Supply nonempty release notes without a {TRAILER} trailer")
    subprocess.run(["git", "tag", "-a", "-F", "-", "--cleanup=verbatim", tag, head],
                   input=f"{notes.strip()}\n\n{TRAILER}: {build}\n", text=True, check=True)


def metadata(tag, repository=None, verify_head=True):
    ref = f"refs/tags/{tag}"
    if git("cat-file", "-t", ref, repository=repository) != "tag":
        sys.exit(f"Expected annotated tag {tag}")
    if verify_head:
        commit = git("rev-parse", ref + "^{commit}", repository=repository)
        if commit != git("rev-parse", "HEAD", repository=repository):
            sys.exit(f"Expected an annotated tag {tag} pointing to HEAD")
    # Read the original message to preserve Markdown line breaks in the notes.
    message = git("cat-file", "tag", ref, repository=repository).split("\n\n", 1)[1]
    signature = git("for-each-ref", "--format=%(contents:signature)", ref, repository=repository)
    if signature and message.endswith(signature):
        message = message[:-len(signature)].rstrip()
    match = re.fullmatch(rf"(.+)\n\n{TRAILER}: ([1-9][0-9]*)\s*", message, re.S)
    if not match or not match[1].strip() or re.search(rf"^{TRAILER}:", match[1], re.I | re.M):
        sys.exit(f"Expected release notes and a final {TRAILER} trailer on {tag}")
    return match[1].rstrip(), match[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    create_parser = commands.add_parser("tag", help="create a local tag from a release notes file")
    create_parser.add_argument("tag")
    create_parser.add_argument("notes", type=argparse.FileType("r"))
    commands.add_parser("notes").add_argument("tag")
    commands.add_parser("xcconfig").add_argument("tag", nargs="?")
    args = parser.parse_args()
    if args.tag:
        version = marketing_version(args.tag)
        if not version:
            parser.error("Expected MAJOR.MINOR[.PATCH][-beta[N]]")
        if args.command == "tag":
            create(args.tag, version, args.notes.read())
            return
        notes, build = metadata(args.tag)
        if args.command == "notes":
            print(notes)
            return
    else:
        version, build = "0.0.0", "0"
    print(f"MARKETING_VERSION = {version}")
    print(f"CURRENT_PROJECT_VERSION = {build}")
    print(f"URK_RELEASE_VERSION = {args.tag or 'development'}")


if __name__ == "__main__":
    main()
