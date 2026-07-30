# normal-01 2026.07.30.5 物件種別インク形状修正候補

`2026.07.30.4` はIllustrator TextFrameの論理boundsだけを元アウトラインへ
合わせていたため、実際の字面が縦に小さかった。本版では一時アウトライン計測により、
編集可能なTextFrameの実インクboundsと各文字幅を元アウトラインへ合わせる。

- `property_type` は `GenWanMin2JP-SB` のライブ文字で、アウトライン化していない。
- font size 17.114pt、
  horizontal scale 103.921%、
  tracking 76。
- 元アウトラインと候補の白マスクはともに761×67px。
- 白画素比 94.4449%、
  IoU 53.5655%。
- 元アウトラインと同じ紫スポットカラー `C=65 M=70 Y=35 K=0` を使用する。
- API入力の改行は空白を挿入せず連結する。
- 共通API・Worker・Illustrator runtimeは変更しない。
- `2026.07.30.4` は上書き・有効化しない。
- Blob upload、DEV DB登録、Windows VM E2E、有効化は未実施。
