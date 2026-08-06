# normal-01 2026.08.06.1 画像解像度最適化候補

`2026.08.05.3`を上書きせず、テンプレートと置換画像の過剰な解像度を抑える。

- 差し替え対象のプレースホルダー4点を72ppi、固定画像3点を300ppiへ再ラスタライズする。
- テンプレート固有の`image_replace.config.json`で`preserveFullSource=false`を指定し、
  置換画像を表示寸法に対応する300dpiへ前処理してからIllustratorへ渡す。
- 元AIは61709539 bytes、候補AIは
  3726926 bytesで、93.961%削減した。
- 現行runtimeの同一入力比較では、文字・位置・`fits`・スタイルが一致し、
  300dpi差分は解像度を変更した固定画像3点の範囲内だけだった。
- Illustratorを毎回再起動して各3回計測したtotal中央値は
  6391ms（22.86%）、
  プロセス全体の中央値は6.575秒短縮した。
- 共通API、Worker、Illustrator runtimeは変更しない。
- API実装による300dpi前処理を同一入力へ適用した結果、入力写真は
  5652949 bytesから704365 bytes、
  最終AIは68583017 bytesから
  14545629 bytes、PDFは
  28555586 bytesから
  7291966 bytesへ減少した。
- 置換写真4点はすべて実効300ppiで、文字・位置・`fits`・スタイルは一致し、
  300dpi視覚差分は写真枠の外側で0画素だった。
- Blob upload、DEV DB登録、Windows VM runtime E2E、Web E2E、視覚承認、有効化は未実施。
