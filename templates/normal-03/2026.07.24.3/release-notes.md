# normal-03-v1 2026.07.24.3 candidate

`2026.07.24.2`を上書きせず、長文pointの装飾枠を修正する新しい不変candidate。

- `.2`のDEV Gate 4では全targetが`fits=true`だったが、原寸目視で`point1`と
  `point2_point3_display`の2行目が白い固定装飾枠の外へ出ることを確認した。
- 白枠を上辺と左右の意匠を維持したまま下端`-419pt`まで拡張し、青い設備帯の上端
  `-420.477pt`との間に1.477ptを確保した。
- `point1`側は右端も`330.2pt`へ拡張した。
- 固定装飾を`fixed_point1_background`、
  `fixed_point2_point3_background`として一意命名した。
- `fixed_text_clearance_contract.json`へ、point文字、白枠、青帯の三者間隔を追加した。
- `point2_point3_display`はArea Textの`MIDDLE`再配置で長文の文字送りが崩れるため、
  TOP基準の論理枠を`top=-397.3pt / bottom=-417.5pt`へ確定し、行送りを
  `12.5pt`へ調整した。標準1行と最長2行を同じ共通runtimeで検証する。
- `.2`で確立したArea Text、最大行数、`point3`の`join_nonempty`、固定文字clearance、
  写真4枠、property version、embedded設備、`pipe_update`の契約は維持する。
- 共通runtimeは変更しない。

ローカルIllustratorとWindows DEV VM Illustratorで標準・長文の差し込みを再実行し、
両環境で警告なし、全targetの`fits=true`を確認した。VMの長文完成AIを再解析し、
14個の動的TextFrameが各1件、差し込み内容と一致することも確認した。pointの文字は
長文時も固定白背景内に収まり、背景から青帯まで1.477ptを維持する。

このcandidateはDEV Blob/DB/API Gate 4と同一versionへの人間承認前である。登録時は
`is_active=false`を維持し、承認前に有効化しない。
