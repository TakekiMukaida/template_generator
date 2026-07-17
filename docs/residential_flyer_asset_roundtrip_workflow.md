# テンプレート資産の本番変換・往復検証フロー

## 目的

`templete_generator`で作成・評価した`base_templete.ai`を
`residential-flyer`の本番資産形式へ変換し、生成された設定ファイルを含む一式を
`templete_generator`へ戻して、本番runtimeによる最終検証を行う。

デザイン作成時の正本と本番変換後の検証資産を分離し、ファイルの上書きや
manifestと実ファイルの不一致を防ぐ。

## 正本の区分

| 区分 | 管理場所 | 役割 |
| --- | --- | --- |
| デザイン正本 | `templete_generator` | 元AIから`base_templete.ai`を作成し、デザインと基本動作を評価する |
| 本番資産 | `residential-flyer` | API・Workerが使用する項目契約と付随ファイルを生成・管理する |
| 本番変換後の検証bundle | `templete_generator` | 本番資産一式を本番runtimeと実物件データで再評価する |

`residential-flyer`へ移したファイルを、元のデザイン正本へ上書きしてはならない。

## 標準フロー

### 1. `templete_generator`でデザイン候補を作成する

1. 元デザインAIから`base_templete.ai`を作成する。
2. テキスト、写真、間取り、フォント、固定要素を確認する。
3. 代表物件で文字収まりとレンダリング差分を評価する。
4. 次の情報をmanifestへ記録する。
   - テンプレートIDとバージョン
   - 元AIのパスとSHA-256
   - `base_templete.ai`のSHA-256
   - 評価日時
   - 使用したruntimeのSHA-256
   - 評価結果

この段階の成果物は、例えば次のようなバージョン付きディレクトリへ固定する。

```text
output/design_candidates/normal-01-v1/
├── base_templete.ai
├── prepare_base_template.config.json
├── text_layout_policy.config.json
├── image_replace.config.json
├── template_manifest.json
└── qa/
```

### 2. `residential-flyer`へ候補AIを渡す

デザイン候補の`base_templete.ai`と、再生成に必要な手書き設定を
`residential-flyer`のバージョン付き資産ディレクトリへコピーする。

```text
storage/blob-assets/templates/normal-01-v1/
├── base_templete.ai
├── text_layout_policy.config.json
└── image_replace.config.json
```

既存の本番パスを直接上書きせず、検証中は`normal-01-v1`のような新しいパスを使う。

### 3. `residential-flyer`で付随ファイルを生成する

DEVのWindows Illustrator VMを起動し、テンプレートビルドを実行する。

```bash
just vm-start
just template-build normal-01-v1 dev
```

ビルドでは`base_templete.ai`を解析し、主に次を生成・更新する。

- `base_text_bounds.json`
- `base_templete_text_frame_metadata.json`
- `adjusted_text_bounds.json`
- `image_replace.config.json`の`widthPx`、`heightPx`、`visibleWindow`

`thumbnail.jpg`は現在の`template-build`では生成されないため、別途作成して配置する。

生成されたJSONを直接修正してはならない。問題がある場合は、
`base_templete.ai`、`text_layout_policy.config.json`、
`image_replace.config.json`などの生成元を修正して再ビルドする。

### 4. 本番変換済みbundleを`templete_generator`へ戻す

`residential-flyer`で生成した資産一式を、元のデザイン正本とは別の
検証用ディレクトリへコピーする。

```text
output/residential_validation/normal-01-v1/
├── base_templete.ai
├── adjusted_text_bounds.json
├── base_text_bounds.json
├── base_templete_text_frame_metadata.json
├── text_layout_policy.config.json
├── image_replace.config.json
├── thumbnail.jpg
├── provenance.json
└── qa/
```

`provenance.json`には最低限、次を記録する。

- コピー元リポジトリとディレクトリ
- コピー日時
- `residential-flyer`のcommit SHA
- 全資産のSHA-256
- テンプレートビルドの実行環境
- 使用したIllustrator/runtimeのバージョン

### 5. 本番runtimeで最終検証する

戻したbundleを、`residential-flyer`から同期した本番runtimeで実行する。

最低限、次を確認する。

- source-referenceで元デザインとの差分が許容範囲内である
- 複数の実物件ですべての動的テキストが収まる
- 項目名がAPIの`displayTextMap`と一致する
- 写真が全枠で置換される
- 間取りが所定の範囲へ配置・埋め込みされる
- 不足フォント、missing frame、missing layerがない
- 固定要素が重複、削除、可変化されていない
- AI、PDF、ログ、最終`adjusted_text_bounds.json`が出力される

検証結果と使用した全ファイルのSHA-256を、検証bundleのmanifestへ記録する。

### 6. 合格したbundleを本番資産として確定する

1. `residential-flyer`側の資産とテストをコミットする。
2. DEV Blobへアップロードする。
3. DEVのTemplateレコードへバージョン付きパスを登録する。
4. DEVでスモークテストを行う。
5. 合格後にPRODへアップロード・登録する。
6. 検証終了後、DEV VMをdeallocateする。

```bash
just vm-stop
```

## 再現性のルール

- 手書き設定は必ずGitで追跡する。
- 生成物だけを残し、生成元設定を追跡外にしてはならない。
- 元の評価済みディレクトリを後続工程で上書きしない。
- コピーは可能な限りスクリプト化し、全ファイルのSHA-256を検証する。
- 同じテンプレートIDを更新する場合も、検証中はバージョン付きパスを使う。
- manifest記録後にファイルを変更した場合は、評価とmanifest生成をやり直す。
- 本番で不具合が見つかった場合は生成JSONを直さず、生成元へ戻って修正する。

## 自動化する場合の責務

将来的には、次の3コマンド相当をRubyスクリプトとして用意する。

1. `generator export`: デザイン候補をSHA付きで`residential-flyer`へ渡す。
2. `residential build`: `template-build`を実行し、本番資産bundleを確定する。
3. `generator import`: 本番資産bundleを別ディレクトリへ戻し、provenanceを生成する。

各処理はコピー先の既存ファイルを暗黙に上書きせず、入力SHAと出力SHAを表示する。
