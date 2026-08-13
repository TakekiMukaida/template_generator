# gracevista-3 2026.08.13.2

状態: STATIC_PASS / VM PENDING / RELEASE BLOCKED

- 写真下の「南東向き」等を表示する`point1`〜`point3`は、元GraceVistaの枠幅を維持して中央配置し、11.265ptへ統一しました。
- 各おすすめポイントは先頭の中黒をテンプレート側で保証し、1行・`fits=true`・overflow 0でPASSしました。
- 物件名は元のGraceVista AIと同じ縦組み位置を維持し、正規の2行入力を許容します。
- リノベーション帯は元デザインに合わせて「物件」を省き、11.803pt・1行でPASSしました。
- Life Informationは施設名をSB、距離をRのまま維持し、22.672ptの共通行送りで揃えました。
- 通常ケースでは選択設備7点を埋込ライブラリから表示し、欠落・重なりはありません。
- Gate 1はsource SHA不変、Gate 2はactual adapter/API 144件を含めPASS、Gate 3は16 process-fresh casesとrepeat AE=0でPASSしました。
- 共通API、Worker、Illustrator runtime、DB、`demo-standard`は変更していません。
- DEV Windows VM、同一versionのユーザー目視承認、アップロード、DB参照変更、activate、pushは未実施です。
