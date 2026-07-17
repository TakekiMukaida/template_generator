# normal_02 他物件PDF追試（2026-07-15）

## 目的

`output/normal_02_release_v3/base_templete.ai`へ、既存の3検証物件とは異なる物件情報PDFを流し、元ネタに合わせた文字サイズ・座標を保ったまま内容を欠落なく表示できるか確認する。

写真と間取りの差による判定ぶれを避けるため、追試2件では画像・間取り置換を無効化し、PDFから抽出・整形した18文字キーだけを差し替えた。

## 入力PDF

- `../residential-flyer/packages/backend/api/tests/data/物件PDF/エクレール小松島301号室.pdf`
- `../residential-flyer/packages/backend/api/tests/data/物件PDF/高品ハイツ１号棟713号室.pdf`

両PDFとも物件情報抽出APIは`status: ok`、`template_id: residential_form_v1`で完了した。

## 結果

| ケース | 結果 | 主な問題 |
| --- | --- | --- |
| エクレール小松島301号室 | 不合格 | Life Information 5行のうち5行目「小松島公園」と距離が欠落 |
| 高品ハイツ1号棟713号室 | 不合格 | Life Information 6行のうち5・6行目が欠落。`point2`が9.539ptから7.2ptへ縮小 |
| 保谷ハウス126号室（既存回帰） | 不合格へ訂正 | Life Information 5行のうち5行目「文理台公園」と距離が欠落 |

物件名、専有面積、間取り、完成予定、アクセス、物件概要は、今回確認した2件では所定位置へ差し込まれた。高品ハイツの長い訴求2・3だけは、結合後の文字列が現在の枠に収まらず、原本ポイント数を維持できなかった。

アクセスの徒歩分数は追加修正後、エクレール小松島の12分と高品ハイツの19分の両方で合格した。2桁では数字の字間を0にし、接尾辞 `分` を数値右端へ追従させる。原本8分を含む3件で23.847pt、上端Y、数値と接尾辞の重なり3.648pt、接尾辞右端140.2pt以内を検査する。

## 原因

Life Informationの出力項目は、`base_text_bounds.json`由来の実行時ポリシーで次のように制限されている。

- `maxLines: 4`
- `maxInputLines: 4`
- `ignoreLayoutDirectives: true`

このため、内容解決側が5行・6行用に`maxLines`と上方向10pt拡張を指定しても、実行ログは`[LAYOUT] requested=5 applied=0 missing=5`となり、5行目以降が差し込み前に切り捨てられる。

高品ハイツの`point2 + point3`は「総戸数340戸の大規模マンション・ペット飼育可(細則有り)」となる。現行枠では原本9.539ptを維持できず、7.2ptまで縮小しても左右約2.05ptのoverflowが残ったため、文字忠実度契約に違反した。

## 検証成果物

- 総合判定: `output/normal_02_release_v3/qa/runtime-validation.json`
- エクレールPDF: `output/normal_02_release_v3/qa/cases/recheck-v1-eclair-komatsushima/output/final_output.pdf`
- エクレールPNG: `output/normal_02_release_v3/qa/cases/recheck-v1-eclair-komatsushima/rendered/final_output.png`
- 高品PDF: `output/normal_02_release_v3/qa/cases/recheck-v1-takashina-heights/output/final_output.pdf`
- 高品PNG: `output/normal_02_release_v3/qa/cases/recheck-v1-takashina-heights/rendered/final_output.png`
- 徒歩8分・12分・19分比較: `output/normal_02_release_v3/qa/walking-time-audit/walking-time-8-12-19-after.png`
- 元ネタ＋エクレール50%重ね: `output/normal_02_release_v3/qa/additional-property-overlays/source-eclair-overlay-50.png`
- 元ネタ＋高品50%重ね: `output/normal_02_release_v3/qa/additional-property-overlays/source-takashina-overlay-50.png`
- 元ネタ＋追試2件の各3分の1重ね: `output/normal_02_release_v3/qa/additional-property-overlays/source-eclair-takashina-overlay-equal-third.png`
- 追試入力: `fixtures/normal_02/cases/recheck-v1-eclair-komatsushima/`、`fixtures/normal_02/cases/recheck-v1-takashina-heights/`

## 判定上の教訓

`fits = true`、PDF生成成功、入力処理ログの`[OK]`だけでは合格にしない。入力の全行と最終TextFrameの全行を比較し、切り捨てられた施設名・距離が1行でもあれば不合格とする。

現在の`base_templete.ai`は、原本どおりの4行表示には忠実だが、物件情報PDFが5行以上のLife Informationを持つ場合に情報を保持できない。一般物件へ適用するには、表示対象を4件へ選定する業務ルールを明示するか、原本レイアウトを再設計して5〜6行を許容する必要がある。

## 2026-07-16 現行手順による再評価

上記は2026-07-15時点の不合格記録である。その後、Life Informationの可変行レイアウトと長文訴求の収まりを修正し、元ネタ同一情報と追加物件をプロジェクト内の最終出力プログラムで再評価した。

`output/normal_02_release_v3/qa/runtime-validation.json`の現行結果は次のとおりである。

| ケース | 現行結果 | TextFrame実測 |
| --- | --- | --- |
| source-reference | 合格 | 元ネタ同一情報、モノクロ差分を確認 |
| adream | 合格 | 原本ポイント数・座標を維持 |
| chisan | 合格 | 原本ポイント数・座標を維持 |
| hoya | 合格 | 5行Life Informationを保持 |
| エクレール小松島 | 合格 | 18/18、Life Information 5行を保持 |
| 高品ハイツ | 合格 | 18/18、Life Information 6行を保持 |

エクレールと高品ハイツの最終`adjusted_text_bounds.json`は全18項目が`fits = true`である。高品ハイツのLife Informationは6行のまま6.677pt、エクレールは5行のまま6.677ptを保持し、`point2`も9.539ptで合格した。入力行と最終TextFrameの全文比較を行っているため、旧手順で発生した「枠には収まるが5行目以降が先に切り捨てられる」状態は残っていない。

最終出力には本プロジェクト内の`local_illustrator/jobs/standard-1/inject_content_to_final_output.jsx`を使い、評価用runtimeのSHA-256は`0293f5566239e66ebafb48cc3dd098f86133a3d8d33041820faa8980a49a0671`で固定した。今後の判定はこの再評価結果を正とし、2026-07-15の不合格表は原因追跡用の履歴として扱う。
