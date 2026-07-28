# normal-03 2026.07.28.2 QR有効化候補

公開済み `2026.07.28.1` を上書きせず作成したimmutable successor。

- normal-03固有契約の `optionalCapabilities.qr` を有効化する。
- 選択帯 `bands/01-ikebukuro-aizawa/band.ai` のQR枠へ、
  フライヤーに登録済みのQR画像を配置する。
- 既存の共通機能は原則有効とし、明示的な非対応根拠がある場合だけ
  capabilityを無効化する。
- `base_templete.ai`、base hue `211.4度`、帯override、
  文字・写真・間取り・設備契約は `2026.07.28.1` から変更しない。
- 共有API、Worker、Illustrator runtimeは変更しない。
- gracevista-01とdemo-standardは変更しない。
- DEV Blob `templates/normal-03-v1-2026.07.28.2/` へ48ファイルを
  SHA-256 read-back一致で配置した。
- inactive候補
  `019fa8df-d531-75d3-8db0-c5a0423cdbea` を作成し、公開済み
  `2026.07.28.1` は変更していない。
- Windows VMの候補2回
  `019fa8f0-ae4e-76fd-962f-a2bc9c8db4cc` と
  `019fa8f8-02b4-7b46-93b8-4339cae9e3ec` は成功した。
  両方で `supportsQr=true`、QR Blob、`qrSlotMeta`、
  Illustratorログの `[QR] placed asset=` を確認した。
- 候補2回の300dpi PDF/AI rasterは絶対差分0pxだった。
- gracevista-01 VM回帰
  `019fa8ff-f22b-7d91-879d-1871a653d04d` は成功した。
- demo-standard legacyは同一入力再実行で300dpi PDF/AI rasterの
  絶対差分0pxだった。
- normal-03とgracevista-01のWARN、ERROR、fallbackは0。
  demo-standard固有の既知legacy WARN 2件は基準と再実行で同一。
- 300dpi目視では、公開版の「準備中」プレースホルダーが候補版で
  実QRへ置換され、QR枠内に収まっている。
- 現在は `VM_PASS_USER_APPROVAL_PENDING`。
  同一 `2026.07.28.2` のユーザー目視承認後にのみDEV有効化する。
