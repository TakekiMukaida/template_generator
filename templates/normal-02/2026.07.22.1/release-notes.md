# normal-02 2026.07.22.1

- `normal-03-v1` 2026.07.20.4 と同一の検証済み AI を、正式な機械 ID
  `normal-02` の新しい不変バージョンとして引き継ぐ。
- residential-flyer 2026.07.20.5 で検証した `point2` / `point3` の独立した
  フォント調整方針を正本へ逆反映する。
- `room_name`、`point1`、`room_size` は元 TextFrame の座標ではなく、
  named-contract-v2 の論理枠へ配置して strict の `fits` 判定と一致させる。
- Blob upload、DB参照変更、DEV/PROD有効化はこの正本候補の作成に含めない。
