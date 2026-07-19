# テンプレート正本

テンプレート資産は、次のバージョン付きディレクトリで管理する。

```text
templates/<template-id>/<version>/
├── base_templete.ai
├── text_layout_policy.config.json
├── image_replace.config.json
├── thumbnail.jpg
├── <optional runtime contract>.json
└── manifest.json
```

`base_text_bounds.json`、`base_templete_text_frame_metadata.json`、
`adjusted_text_bounds.json` は `residential-flyer` の取り込み工程で再生成するため、
この正本ディレクトリには保存しない。

`manifest.json` の `sourceCommit` は、このリポジトリで4つの入力資産と、
`sidecarFiles` に列挙する任意runtime contractを最初に固定したcommitを指す。
manifest自身はその次のcommitで追加する。sidecarはファイル名とSHA-256を
`sidecarFiles` に記録し、正本commitにも同じ内容を含める。

全bundleの必須ファイル、SHA-256、`sourceCommit`を検証する。

```bash
ruby scripts/validate_template_bundles.rb
```

## 2026-07-17 回収分

| templateId | version | 回収元 |
| --- | --- | --- |
| `normal-01` | `2026.07.17.1` | `residential-flyer/storage/blob-assets/templates/normal-01` |
| `normal-03-v1` | `2026.07.17.1` | `residential-flyer/storage/blob-assets/templates/normal-03-v1` |
| `gracevista-1-v1` | `2026.07.17.1` | `residential-flyer/storage/blob-assets/templates/gracevista-1-v1` |

## 2026-07-18 修正版

| templateId | version | 変更内容 |
| --- | --- | --- |
| `normal-01` | `2026.07.18.2` | 図面レイヤー名を `図面` へ正本化。151 × 314 pt の配置枠と注意書きは維持 |

## 2026-07-19 residential受け渡し候補

| templateId | version | 変更内容 |
| --- | --- | --- |
| `normal-03-v1` | `2026.07.19.1` | 設備library/slotとRENOVATION/REFORM outline library/slotを内包。既知のGate未合格があるため非公開候補として受け渡し |
