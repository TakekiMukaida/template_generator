# gracevista-3 2026.08.12.14

状態: LOCAL GATE PASS / DEV GATE PENDING / RELEASE BLOCKED

- 復元された元`base_template.ai`相当のデザインを正本として、新しい不変versionへ作り直します。
- 物件名、3つのおすすめポイント、改修時期・状態の文字サイズと位置を元AIの値へ戻します。
- 元AIに含まれる固定の改修済み設備を表示・印刷状態のまま保持し、動的設備差し替えは無効化します。
- Life Informationは両列を同じ上端・最大6.5pt・7.5pt送りに揃え、施設名だけを太字にします。
- 物件詳細は意味のまとまりを保つ4行へ正規化し、元AIと同じ領域へ差し込みます。
- DBスキーマ、Alembic、共通API、Worker、Illustrator runtime、PROD、goldenは変更しません。
- Gate 1と実物件5件のローカル視覚検証は合格済みです。DEV Blob/DB stage、Windows VM Gate、ユーザー同一version承認は未実施です。
