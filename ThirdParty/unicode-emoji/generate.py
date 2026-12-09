#!/usr/bin/env python3
"""Generates emoji.tsv, the emoji catalog of the launcher, from Unicode data.

Downloads emoji-test.txt of the pinned Emoji version and the English and
Japanese CLDR annotations from the npm registry, then writes one line per
fully-qualified emoji, in the CLDR order of emoji-test.txt:

    <emoji> TAB <English name> TAB <Japanese name> TAB <keywords>

The keywords are the English and Japanese CLDR keywords joined by " | ".
Skin tone variants and the emoji components are left out, so that one search
lists each emoji once.

Run it from anywhere; it writes emoji.tsv next to itself:

    python3 ThirdParty/unicode-emoji/generate.py
"""

import io
import json
import pathlib
import tarfile
import urllib.request

# Emoji 16.0 is the version that macOS 15.4, the deployment target, draws.
# A newer emoji would show as an empty box there.
EMOJI_VERSION = "16.0"
CLDR_VERSION = "49.0.0"

EMOJI_TEST_URL = f"https://unicode.org/Public/emoji/{EMOJI_VERSION}/emoji-test.txt"
NPM_URL = "https://registry.npmjs.org/{name}/-/{name}-{version}.tgz"

SKIN_TONES = {chr(code) for code in range(0x1F3FB, 0x1F400)}
VARIATION_SELECTOR = "️"


def download(url):
    with urllib.request.urlopen(url) as response:
        return response.read()


def read_npm_json(package, member):
    data = download(NPM_URL.format(name=package, version=CLDR_VERSION))
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        return json.load(archive.extractfile(f"package/{member}"))


def load_annotations(locale):
    """Maps each emoji without variation selectors to its name and keywords."""
    annotations = {}
    for package, folder in [
        ("cldr-annotations-full", "annotations"),
        ("cldr-annotations-derived-full", "annotationsDerived"),
    ]:
        document = read_npm_json(package, f"{folder}/{locale}/annotations.json")
        root = document["annotationsDerived" if folder == "annotationsDerived" else "annotations"]
        for emoji, entry in root["annotations"].items():
            key = emoji.replace(VARIATION_SELECTOR, "")
            annotations[key] = (entry.get("tts", [""])[0], entry.get("default", []))
    return annotations


def read_emoji_test():
    """Yields the fully-qualified emoji of emoji-test.txt with their names."""
    group = ""
    for line in download(EMOJI_TEST_URL).decode("utf-8").splitlines():
        if line.startswith("# group:"):
            group = line.split(":", 1)[1].strip()
            continue
        if not line or line.startswith("#") or "; fully-qualified" not in line:
            continue
        if group == "Component":
            continue
        codes = line.split(";", 1)[0].split()
        emoji = "".join(chr(int(code, 16)) for code in codes)
        if SKIN_TONES & set(emoji):
            continue
        # "# 😀 E1.0 grinning face"
        name = line.split("#", 1)[1].strip().split(" ", 2)[2]
        yield emoji, name


def clean(text):
    return " ".join(text.replace("\t", " ").split())


def main():
    english = load_annotations("en")
    japanese = load_annotations("ja")
    lines = []
    for emoji, name in read_emoji_test():
        key = emoji.replace(VARIATION_SELECTOR, "")
        _, english_keywords = english.get(key, ("", []))
        japanese_name, japanese_keywords = japanese.get(key, ("", []))
        keywords = []
        for keyword in english_keywords + japanese_keywords:
            keyword = clean(keyword)
            if keyword and keyword not in keywords:
                keywords.append(keyword)
        fields = [emoji, clean(name), clean(japanese_name), " | ".join(keywords)]
        lines.append("\t".join(fields))
    output = pathlib.Path(__file__).with_name("emoji.tsv")
    output.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Wrote {len(lines)} emoji to {output}")


if __name__ == "__main__":
    main()
