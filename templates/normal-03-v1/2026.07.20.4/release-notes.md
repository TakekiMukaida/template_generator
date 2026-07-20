# normal-03-v1 2026.07.20.4

- 価格を周囲の数値と同じ `KinutaMaruMaruGCSrStdN-R` へ統一し、
  横比率を92%として論理枠内へ収める。
- `life_information_distance` の論理枠右端を
  12.1pt 広げ、リーダー点を増やす。
- 同論理枠の左端も
  12pt 広げ、
  各行の名前幅に応じてリーダー点数を変えられるようにする。
- `walking_time.verticalAlign` を `MIDDLE` に戻し、2桁の徒歩分数を枠中央へ配置する。
- `walking_time` の論理枠を
  3pt下げ、表示位置を補正する。
- `2026.07.20.1` の4写真枠 `preserveFullSource` は維持する。
- Blob upload、DB参照変更、DEV/PROD有効化はこのcandidate準備に含めない。
