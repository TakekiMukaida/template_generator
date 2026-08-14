# gracevista-3 2026.08.14.16

状態: DEV ACTIVE / PUBLIC SMOKE PASS

- 物件名を2.78pt左へ移動し、物件名と部屋番号の実出力中心を93.5945ptで一致させました。
- おすすめポイントの論理幅を左右110.375〜540.375ptへ限定し、中央325.375ptで揃えました。
- おすすめポイントは1つのTextFrame、1行、tracking 100、項目間「全角空白＋・」2箇所で統一します。
- 実物5物件すべてで左右overflow=0、中心一致、個別runなしを確認しました。
- 最長例でも10.9ptを維持し、他4物件は11.265ptです。
- Local Gate 1〜3は合格（18 process-fresh cases、WARN / ERROR / fallback / overflow=0）です。
- 実物5物件は全件合格しました。
- 共通API、Worker、Illustrator runtime、DB schema、demo-standard資産は変更していません。
- 2026-08-14T19:51:06+09:00に、AI SHA `ec63bc4335927b9188cdd5875204483dafd0abd135457a2d1b4a0144bbaa3955`を対象としてDEV反映の明示承認を受けました。
- Blob prefix `templates/gracevista-3/2026.08.14.16/`へ58ファイルを配置し、全件の読戻しSHAを照合しました。
- DEV検証UUID `019ffff7-1080-7b8d-9ec0-8a00af690b16`でWindows VM Gateを実行しました。
- 14.15との差分は`point1`と`room_name`だけで、許可2領域外の300dpi差分はPDF / AIとも0でした。
- normal-03、gracevista-01、demo-standardは同一入力のJSON・ログ・PDF / AI差分0でした。
- 同じUUIDを公開キー`gracevista-3`へ昇格し、公開ジョブ`01a00014-3591-7dff-b5b1-bc682fc2ec29`が候補出力と完全一致しました。
- WARN / ERROR / fallbackは0、DB schema変更は0、demo-standardのDB・資産変更は0です。
- pushは未実施です。
