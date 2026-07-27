# normal-03 2026.07.27.3 間取り元frame位置復旧候補

目視不採用候補 `2026.07.27.2` を上書きせず作成した
immutable successor。

- 元AIの `room_type` TextFrame左端は 528.971pt。
- `2026.07.27.2` の4LDKは論理枠中央へ再配置され、
  左端が 520.383pt（元AI比 -8.588pt）になっていた。
- `room_type.preserveSourceFramePlacement`だけを`true`へ戻し、
  元AIのTextFrame位置を保持する。
- AI本体・他のpolicy・共通API・Worker・Illustrator runtime・
  gracevista-01は変更しない。
- ローカル、DEV VM、公開経路、有効化は未実施。
