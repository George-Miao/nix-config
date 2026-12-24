# Extra vocabulary for Fcitx5: Rime Ice and Mozc

The [GUI configuration](../unit/home/fcitx5.nix) uses 自然码双拼 with Rime Ice for Chinese and Mozc for Japanese. Start with 萌娘百科 for Chinese names and the Nico x Pixiv list for Japanese names. For everyday Japanese as well as fandom terms, consider Mozc UT instead of importing several large user dictionaries.

## Chinese: extend Ice, keep 自然码

The [自然码 schema](https://github.com/iDvel/rime-ice/blob/2026.06.30/double_pinyin.schema.yaml#L163-L167) reads `rime_ice` and applies its own double-pinyin rules. Use toneless full pinyin in the tables. [Nixpkgs `rimeDataPkgs`](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/by-name/fc/fcitx5-rime/package.nix) makes files available; append each table to [Ice's `import_tables`](https://github.com/iDvel/rime-ice/blob/2026.06.30/rime_ice.dict.yaml#L7-L17) after the defaults so Ice wins on duplicate weights. Use `.dict.yaml`, not the Fcitx Pinyin `.dict` binaries.

The counts below compare distinct text in the first column against the five [Ice 2026.06.30 tables](https://github.com/iDvel/rime-ice/tree/2026.06.30/cn_dicts) enabled here: `8105`, `base`, `ext`, `tencent`, `others`. A missing entry may still be composable. Counts overlap and do not measure candidate rank.

| Source | Absent from Ice / total | Examples and tradeoffs |
| --- | ---: | --- |
| [萌娘百科](https://github.com/outloudvi/mw2fcitx/releases/tag/20260911) | 102,093 / 129,814 | 葬送的芙莉莲, 后藤一里, 千早爱音, 芙宁娜, 鸣潮. Native [`rime-moegirl`](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/by-name/ri/rime-moegirl/package.nix). Content CC BY-NC-SA 3.0, generator MIT. |
| [网络梗 `meme`](https://github.com/zhangzixin1221/rime-dict/blob/c1bd0c8865e795689547d3315908be5acf0d5c32/cn_dicts/meme.dict.yaml) | 79 / 514 | 吃谷, 谷圈, 互联网嘴替, 旅游搭子. Take only this [GPL-3.0 table](https://github.com/zhangzixin1221/rime-dict#许可与致谢), not the 小鹤 schema. Some weights exceed 8 million; prefer just the missing entries at modest weights. |
| [Ninan everyday phrases](https://github.com/2ouf3i/rime-hotwords-dict/blob/cab32a72cf6b5249a8cb6dddf951612a86ce7361/inputs/2026-12-20-ranked/everyday-phrases.txt) | 204 / 204 | 我晚点到, 到了告诉我, 明天几点见. Add a Rime header and reorder `text, weight, pinyin` to `text, pinyin, weight`. [GPL-3.0 project, Tatoeba attribution CC BY 2.0 FR](https://github.com/2ouf3i/rime-hotwords-dict/blob/cab32a72cf6b5249a8cb6dddf951612a86ce7361/NOTICE.md#everyday-phrases--tatoeba-cc-by-20-fr). |
| [Wikipedia `web-slang`](https://github.com/felixonmars/fcitx5-pinyin-zhwiki/releases/tag/0.3.1) | 166 / 423 | 世界是个草台班子, 吸猫. Separate `web-slang-20261018.dict.yaml`, not included in [`rime-zhwiki`](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/by-name/ri/rime-zhwiki/package.nix). Includes placeholders and mixed Latin forms. [Wikimedia data terms apply](https://github.com/felixonmars/fcitx5-pinyin-zhwiki#readme). |

The first three together add **102,366 distinct forms**. For businesses and transit, the [full Chinese Wikipedia release](https://github.com/felixonmars/fcitx5-pinyin-zhwiki/releases/tag/0.3.0) includes 小田急电铁, 松屋食品 and 淀桥相机, but the April 2026 table has over 1.6 million rows. For game-specific terms, [原神 `yuanshen.dict.yaml`](https://github.com/ael-v/rime-genshin-dicts) is a native Rime table for noncommercial fan use.

## Japanese: choose a user import or a system dictionary

**Without a rebuild:** use Mozc Dictionary Tool's [Import as new dictionary](https://github.com/google/mozc/blob/master/src/gui/dictionary_tool/dictionary_tool.cc#L451-L459). Keep each source separate so it can be removed independently. [Mozc accepts](https://github.com/google/mozc/blob/0136c35782536cb43d710575c311cd4185982738/src/client/user_dictionary/user_dictionary_importer.cc#L291-L323) tab-separated reading, word, part of speech and optional comment.

- [Nico x Pixiv](https://github.com/ncaq/dic-nico-intersection-pixiv): 102,213 [Mozc-format rows](https://raw.githubusercontent.com/ncaq/dic-nico-intersection-pixiv/4f70c459a3ae9792ba66c857d892d6e353dd3598/public/dic-nico-intersection-pixiv-google.txt), April 2024. Includes 後藤ひとり, 葬送のフリーレン, 薬屋のひとりごと, 限界オタク and 草不可避. The author filters unusual readings. MIT covers the code, not a blanket license for the scraped data.
- [ニコニコ大百科IME辞書](https://tkido.com/blog/1019.html): [276,989 entries on 2026-12-23](https://tkido.com/nicoime/nicoime_latest.html). `nicoime_msime.txt` includes 推し活, サイゼリヤ and マツモトキヨシ but also joke readings such as ちょうなん for 竈門炭治郎. Prefer selected entries over stacking both lists. The author credits third-party rights holders.
- Focused alternatives: [東方Project](https://9lab.jp/works/dic/th-dic/), [アイマスDB](https://ime.imas-db.jp/), [原神](https://github.com/kotofurumiya/genshin-dict), [声優人名辞書](https://debuyoko.com/1593/). [AquaMozc](https://github.com/jiro-aqua/aquamozc-dictionary) supplies station and place names but its [2018 data](https://github.com/jiro-aqua/aquamozc-dictionary/commit/84fa33aa5d8c59a72333d607539848bbe83e37d7) misses newer stations.

**With a Nix rebuild:** the pinned [Fcitx addon](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/by-name/fc/fcitx5-mozc/package.nix) accepts a `mozc` dependency. [`mozc-ut`](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/by-name/mo/mozc-ut/package.nix) combines eight sources. Alternatively, [select individual dictionaries at build time](https://github.com/NixOS/nixpkgs/blob/0e38b80e89954d74990f056730ca713b6d95cdd6/pkgs/by-name/mo/mozc/package.nix#L219-L230). These are [mixed-license system data](https://github.com/utuhiro78/merge-ut-dictionaries#license), not user imports.

| UT source at the pinned revision | Examples in the source data |
| --- | --- |
| [SudachiDict](https://github.com/utuhiro78/mozcdic-ut-sudachidict/tree/13129ddebe1cb8eabb63feccbe157adec4e1de01) | 置き配, 交通系ICカード, モバイルSuica, 推し活, 後藤ひとり |
| [Japanese Wikipedia](https://github.com/utuhiro78/mozcdic-ut-jawiki/tree/365cfde5ccc60a9fd980a15d83d30572f4839e4b) | 新宿御苑前駅, マイナンバーカード, ブルーアーカイブ, 五条悟 |
| [Japan Post place names](https://github.com/utuhiro78/mozcdic-ut-place-names/tree/7e2b4422837846ea2e78d1a34856d95001d5941a) | 神田佐久間町, 外神田, 浅草橋 |
| [NEologd](https://github.com/utuhiro78/mozcdic-ut-neologd/tree/d8307abf02b830b185c9320822cffa0d0787c54e) | エモい, 既読スルー, 神回, 飯テロ |
