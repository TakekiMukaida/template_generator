# gracevista-2 2026.07.29.7

- `2026.07.29.1` から `2026.07.29.6` までを上書きしない immutable
  source candidate。
- 凍結 predecessor の固定黒マーカー3個を除去し、`point2` trackingを
  `110→0` にした状態を維持する。
- bus accessは左の停留所名（最大3行）と右の乗車・停歩時間へ分離し、
  long fixtureをcross-target collision 0 / overflow 0で描画する。
- embedded equipmentの `all_wallpaper` / `flooring` を92%へ縮小し、
  2 item slotを固定frame内で衝突しない位置へ調整する。
- `bus_access_v1` はgeneric runtimeの明示opt-inで、3表示keyを
  all-or-noneで所有する。
- photo 2、plan 1、embedded equipment component 12 / named slot 28を維持。
- derived JSON、Gate evidence、VM由来物はsource bundleへ混在させない。
- Windows VM、Blob、DB、upload、activation、PROD、push、goldenは未実施。
- `releaseReady=false`。
