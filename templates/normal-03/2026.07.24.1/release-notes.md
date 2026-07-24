# normal-03-v1 2026.07.24.1 source-faithful candidate

`normal-03-v1` の既存DEV登録を上書きせず、新しい不変candidateとして作成した。

- `point2` と任意の `point3` を `point2_point3_display` へ `join_nonempty` する。
- `point3` が空のときは区切り記号も出さず、両方が空なら物理枠をclearする。
- 元ネタの文字runと配置を保つため、完了日と完了表示を
  `completion_date_and_is_it_done`、鉄道と路線を `route_display` へ結合する。
- `walking_time` と `room_size` は数値だけを差し替え、固定接尾辞をoutline化してcleanup対象外に置く。
- 写真4枠はclipped groupと固定キャプションを分離し、元画像全体を保持する。
- 固定広告内の`fixed_kids_support_photo`は`fixed_raster_contract.json`と
  `image_replace.config.json.protectedCandidates`の両方へ宣言し、差し替え禁止とする。
- 改修済み設備はembedded library / slot / outputの3境界で管理する。
- `pipe_update`（配管更新）を交換済み設備の対応項目に含める。
- debug、property-version library/slot、equipment library/slotは非表示・非印刷。
- `adjusted_text_bounds.json`へ`strict-named-contract-v1`を明示し、既存テンプレートの
  legacy挙動とは実行経路を分離する。
- sourceとの300dpi差分は、正規化RMSEが0.0249849から0.0196773へ、
  12%閾値の白pixel数が38,041から18,224へ減少した。
- local Illustratorのクリーン起動では、point3あり・なし・point2/point3両方なしの
  3fixtureが、写真4枚、plan、property version、設備13点を含めて成功した。
- 共通Illustrator runtimeはcommit
  `0590e96b09eb2d1c2a19dfafe838183f9765e239`でlive DOM再解決と
  strict/legacy profile分離を行った。既存`demo-standard`のVM出力は旧runtime比
  300dpi差分0pixelである。
- DEV VM Illustratorでは、point3あり・なし・point2/point3両方なし・元ネタ同一データの
  4fixtureがすべて成功した。WARN、ERROR、fallback、item failureは0件で、
  写真4枚、plan、property version、設備（`pipe_update`を含む）も全件合格した。
- 最終runtimeでの4fixtureは、前回合格runtime比の300dpi差分がすべて0pixelである。

このbundleはローカルIllustratorとDEV VM Illustratorのtemplate/runtime検証済みである。
Blob/DBへのDEV登録、API経由E2E、人間の最終目視承認は別Gateとする。
