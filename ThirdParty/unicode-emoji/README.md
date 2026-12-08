# Unicode emoji data

The emoji search of the launcher reads `emoji.tsv`, which `generate.py` builds from Unicode data.

- Emoji list and English names: `emoji-test.txt` of [Emoji 16.0](https://unicode.org/Public/emoji/16.0/), the version that macOS 15.4, the deployment target, draws.
- Japanese names and the English and Japanese keywords: the CLDR annotations, from the npm packages `cldr-annotations-full` and `cldr-annotations-derived-full` (v49.0.0).
- License: Unicode License v3, in `UNICODE-LICENSE.txt`. The app bundles both files under `Contents/Resources`. The file has its own name, because the license of pocketpy is already bundled as `LICENSE`.

`emoji.tsv` holds one fully-qualified emoji per line, in the CLDR order of `emoji-test.txt`, with four tab-separated fields: the emoji, its English name, its Japanese name, and the keywords joined by ` | `.
Skin tone variants and the emoji components (skin tones and hair styles on their own) are left out, so that one search lists each emoji once.

To upgrade, change `EMOJI_VERSION` or `CLDR_VERSION` in `generate.py`, then run it and `mise run test`:

```bash
python3 ThirdParty/unicode-emoji/generate.py
```
