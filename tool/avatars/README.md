# Jma3a avatar collection

80 original portraits (40 men, 40 women) bundled as SVG in `assets/avatars/`
and listed in `lib/features/avatar/data/avatar_collection.dart`.

| File | What it is |
|---|---|
| `gen.py` | The drawing template: one shared rig (framing, line weight, lighting) plus every trait: faces, hair, beards, turbans, darraa, hijab, melhfa, prints, glasses. |
| `preview.json` | The 16 avatars approved in the preview batch (kept unchanged). |
| `build_catalog.py` | Builds `specs.json`: the preview 16 plus 64 more, and checks that no two avatars share face, skin, hair/hijab, expression and beard. |
| `describe.py` | Writes `catalog.json`: id, category, name, style, clothing, skin tone, hair/hijab, facial features, file names. |
| `build.sh` | Runs all of the above and copies the SVGs into `assets/avatars/`. `--png` also writes 512×512 transparent PNGs to `tool/avatars/png/` (macOS `sips`). |

Rules the app relies on (enforced by `test/avatar_collection_test.dart`):

- ids are `male_001`…`male_040` and `female_001`…`female_040`; never rename or reuse one, since saved profiles store the id;
- 512×512 `viewBox`, transparent, no text, images or remote references;
- no `patternTransform`, because the app's SVG renderer ignores it.

A profile stores its choice in `profiles.avatar_config` as `{"preset": "male_007"}`.
