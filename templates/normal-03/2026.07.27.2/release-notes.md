# normal-03 2026.07.27.2 物件名1行fit修正候補

失敗候補 `2026.07.27.1` を上書きせず作成した
immutable successor。

- 元ネタ一致AI・白背景・間取り・m²・価格・完成予定日・Accessは
  `2026.07.27.1` と同一。
- `room_name.preserveSourceFramePlacement`だけを`false`に変更し、
  長い1行物件名を元TextFrame幅ではなく論理枠で検証する。
- 共通API・Worker・Illustrator runtimeとgracevista-01は変更しない。
- ローカルIllustratorで実物件2件と徒歩8・10・12・19・99分を再生成し、
  WARN・ERROR・fallback・overflowが0であることを確認した。
- Gate 1、strict、設備、物件版、白背景の静的監査はすべて合格した。
- 元ネタ・修正前・修正後を300dpiで比較し、指摘6項目とAccessの維持を
  数値・目視の両方で確認した。
- DEV VM、公開経路、有効化は未実施。ユーザーの同一版目視承認を待つ。
