"""Compare two local Airloom appcasts without contacting a release service."""
import argparse
import re
import xml.etree.ElementTree as ET

SPARKLE = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"


def versions(feed):
    items = ET.parse(feed).findall("./channel/item")
    if len(items) != 1:
        raise ValueError("Expected one Airloom update per appcast")
    version = items[0].findtext(SPARKLE + "shortVersionString", "")
    build = items[0].findtext(SPARKLE + "version", "")
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version) or not re.fullmatch("[0-9]+", build):
        raise ValueError("Invalid marketing version or build number")
    return tuple(map(int, version.split("."))), int(build)


def check_order(published, candidate):
    previous_version, previous_build = versions(published)
    next_version, next_build = versions(candidate)
    if next_version <= previous_version:
        raise ValueError("Marketing version must increase")
    if next_build <= previous_build:
        raise ValueError(f"Sparkle build {next_build} must exceed published build {previous_build}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("published")
    parser.add_argument("candidate")
    args = parser.parse_args()
    try:
        check_order(args.published, args.candidate)
    except (ValueError, ET.ParseError, OSError) as error:
        parser.error(str(error))
