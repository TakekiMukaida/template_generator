# gracevista-3 2026.08.14.8

状態: GENERATOR VISUAL PASS / DEV VM・ユーザー承認待ち

- 物件名の論理枠を高さ174ptへ拡張し、元AIの20.305ptを維持しました。
- 長い物件名は語の境界を優先し、カタカナ語を途中で分割しない最大2列の縦組みにしました。
- 横線の上を物件名、下を漢数字の部屋番号として維持します。
- 駅名は`「駅名」駅`と表示し、固定装飾と重複させません。
- 「新規リノベーション」は11.803pt、完了予定日は7.869pt・y=-30.437ptで元AIの高さを維持します。
- Life Informationは施設名に`■ `を付け、距離列をx=590ptから左揃えにしました。
- 改修済み設備、おすすめポイント、写真、間取りの既存契約を維持しています。
- Local Gate 1〜3は合格（17 process-fresh cases、repeat raster AE=0、WARN / ERROR / fallback / missing / overflow=0）です。
- 実物5物件は全件合格しました。
- `normal-03`と`demo-standard`は変更前後のadapter JSON・adjusted項目・ログが一致し、AI/PDF raster AE=0です。
- Worker、Illustrator runtime、DB schemaは変更していません。
- source commit: `f2cbde564b95489a105c8352e5b42491ec3018fc` / API commit: `d357e06486fa82e973380d58587d013cc5fefd66`
- Blob upload、DEV検証DB、Windows VM Gate、公開用DB、activate、pushは未実施です。
