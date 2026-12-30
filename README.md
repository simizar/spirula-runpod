# 同梱アプリ（2026-12-26）

| アプリ | バージョン | 起動 |
|---|---|---|
| Spirula Studio | v2026.12.15（Vulkan版） | デスクトップのアイコン、または端末で `spirula` |
| LichtFeld Studio | v0.5.5（CUDA版） | デスクトップのアイコン、または端末で `lichtfeld` |

- GPUは**分割されていないもの**を選ぶ。両アプリはVulkanを使うが、分割GPU（MIG）は名前に `+gfx` が付くものしか対応しない。使えないGPUでは、デスクトップを開いたときに警告が出る。
- Spirulaの画面は、VirtualGLを通してNVIDIAのGPUで描画する。使えないときは自動でCPU描画に戻る（動くが重い）。端末で `spirula` を実行すると、最初の行にどちらで描画しているかが出る。学習は `spirula train` で画面なしでも実行できる。
- LichtFeld Studioの要件はNVIDIAドライバー570以上、Turing世代（compute capability 7.5）以上のGPU。Pod作成時の絞り込みではCUDA 12.8以上を選ぶ。
- LichtFeld Studioは起動先のGPUに合わせた変換を初回起動時に行うため、最初だけ時間がかかる。
- 両アプリはGPLv3等で配布されている。ビルド元とライセンスは `/opt/spirula-studio/` と `/opt/lichtfeld/` の `SOURCE.txt`、`LICENSE` にある。
- 土台は素のUbuntu 24.04。PyTorch、Jupyter、CUDA開発ツール、SSHサーバーは入っていない。

## バージョンを更新する

- Spirula Studio: `Dockerfile.spirula` の `SPIRULA_TAG` と `SPIRULA_COMMIT` を両方変更する。
- LichtFeld Studio: `Dockerfile.lichtfeld` の `LICHTFELD_TAG`、`LICHTFELD_COMMIT`、`VCPKG_COMMIT` を変更する。`Dockerfile.lfsextra`（インストール手順から漏れるファイルを補う）も同じ値にそろえる。

両アプリは別々のイメージ（タグ `名前-バージョン-ハッシュ`）としてビルドし、それぞれのDockerfileを変更しない限り再利用する。

## ブランチで試す

Actions → Build Spirula RunPod → Run workflow で対象ブランチを選ぶ。`latest` はmainのビルドでだけ更新されるので、ブランチのビルドで置き換わることはない。

## 起動しているイメージの版を確かめる

デスクトップの日付のアイコン（例 `2026-12-29 xxxxxxx`）に表示され、開くと詳しく見られる（端末では `show-version.sh`）。間をハイフンでつないだものがイメージのタグなので、Runpodでは `ghcr.io/simizar/spirula-runpod:2026-12-29-xxxxxxx` の形で指定すると見比べられる。

---

# 追加機能の使い方（2026-11-04）

- GUIブラウザ: Mozilla公式APTのFirefox DEB版（日本語パック・日本語フォント）。snap不要。XFCEのアプリ一覧からFirefoxを開くか、studio端末で `firefox` を実行。
- Driveコピー: イメージに `/usr/local/bin/download-gdrive.sh` を配置。起動時の自動ダウンロードは行わない。
- 起動時に `/workspace` と `/workspace/Spirula_Input` をstudioが書き込めるよう準備。既存フォルダ内部のファイル所有者は再帰変更しない。以前rootが作った既存ファイルは個別の権限修正が必要な場合がある。
- NVIDIA環境変数、SpirulaのVulkanビルド、KasmVNC 1.5.0、XFCE起動方法は維持。

## 1. ビルドする

mainへ反映するとGitHub Actionsが自動ビルド（README等の.mdだけの変更では動かない）。手動の場合は Actions → Build Spirula RunPod → Run workflow。
完了後、Summaryの `ghcr.io/simizar/spirula-runpod@sha256:...` を控える。
バージョンを特定できる `sha-コミットID` タグも付く。ビルドにはGoogle認証情報を渡さない。
最後のsmoke testはブラウザ・コマンドの存在と秘密ファイルがないことを確認する。GPU/GUIの実動作はPodで確認する。

## 2. 次のPodを起動する

1. 現Podのrclone設定を安全に退避する（下記の既存手順を参照）。
2. 新Podのイメージに上記digestを指定する。
3. GPU、HTTPポート8444、VNC_PASSWORDは現在と同じ設定を使用する。起動コマンドはイメージ既定を使い、root起動を維持する。
4. 永続ボリュームを `/workspace` にマウントする。
5. 新しいボリュームなら `RCLONE_CONF_B64` にRunPod Secretを参照させる。既存の永続rclone設定があればそちらを優先する。
6. デスクトップへ接続し、studio端末を開く。

## 3. Driveとやり取りする

| アイコン | 端末 | コピー元 → コピー先 |
|---|---|---|
| Google Driveから取得 | `download-gdrive.sh` | Driveの `runpod_workspace/input` → `/workspace/Spirula_Input` |
| Google Driveへ保存 | `upload-gdrive.sh` | `/home/studio/Spirula_Output` → Driveの `runpod_workspace/output`（フォルダはZIPにまとめる） |
| Google Driveから戻す | `restore-gdrive.sh` | Driveの `runpod_workspace/output` のZIPを選ぶ → `/home/studio/Spirula_Output` に展開 |

どれもコピーで、コピー先だけにあるファイルは消えない。取得では同じ名前のファイルが上書きされる。戻すときは、Podにすでにあるファイルを上書きしない。保存にはrclone設定のscopeを `drive` にする必要がある。

### 成果物の保存先

成果物は `/home/studio/Spirula_Output` に保存する。Podのコンテナディスク上にあり、**Podを停止・再起動すると消える**ので、終わったらすぐDriveへ保存する。
Spirulaの「終了時に実行するコマンド」に `upload-gdrive.sh` を指定すると、終了時に自動で保存する（失敗時も実行、自分で止めたときは実行しない）。
`Spirula_Output` 直下のフォルダごとに `フォルダ名.zip` を作って送る。直下の `.ply` やZIPはそのまま送る。変わっていないフォルダは送り直さない。同じPodで保存し直すと上書きになり、以前のPodで保存した同じ名前のファイルは `runpod_workspace/output_previous/日時` へ移す。ZIPの分だけコンテナディスクを使う。空きが足りなければフォルダのまま送る。

### 学習が終わったら保存してPodを止める

デスクトップの「学習後に保存してPodを止める」（`stop-when-done.py`）を開いておくと、LichtFeldの学習が完走したときに、学習結果をPLYで書き出し、`Spirula_Output` をDriveへ保存し、3分待ってからPodを停止する。学習の前でも途中でも開ける。

- 取り消すには、ウィンドウを閉じるか Ctrl+C を押す。
- 途中で止めた学習、エラーで終わった学習、書き出しやDriveへの保存に失敗したときは、Podを止めない。
- 学習を待たずに、いまある成果物を保存して止めるには `stop-when-done.py --now` を実行する。
- Podは削除（Terminate）ではなく停止（Stop）する。コンテナディスクのデータは消える。
- RunPodが自動で設定する `RUNPOD_POD_ID` と `RUNPOD_API_KEY` を使うので、設定は不要。

### Driveから取得する

まずコピー予定を確認:

```sh
download-gdrive.sh --dry-run
```

次に実行（デスクトップの「Google Driveから取得」アイコンでも同じ処理が動く）:

```sh
download-gdrive.sh
```

`gdrive:runpod_workspace/input` の中身を `/workspace/Spirula_Input` にコピーする。
同一ファイルはスキップし、コピー先にしかないファイルは削除しない。再実行も可能。
remote名は `gdrive` が必要。認証内容をコマンドへ直接書かない。

Runpodのボリュームはファイルの更新日時を変更できないため、日時は引き継がない。取得済みのファイルはサイズだけで比べるので、同じ名前・同じサイズで中身だけ変えたファイルは、Pod側を消してから取得し直す。

## 4. 新Podで動作確認する

```sh
firefox
nvidia-smi
vulkaninfo --summary
```

Firefoxでページを開く。Spirula StudioとLichtFeld Studioをアイコンから起動し、入力を開いて既知のGPU処理を試す。
Podを再起動し、再びDriveコピーとSpirulaを確認してから旧Podを終了する。
イメージのビルドだけでは既存Podは更新されない。

参考: [Mozilla公式DEB導入](https://support.mozilla.org/en-US/kb/install-firefox-linux)、[rclone copy](https://rclone.org/commands/rclone_copy/)。

---

# Spirula Studio GPU desktop for RunPod

## 変更内容

- ビルド時: rcloneをUbuntuパッケージから導入。Vulkan、KasmVNC 1.5.0、XFCEは維持。
- 起動時（root必須）: マウント後の `/workspace` 自体だけをstudioが書込可能にする。ネットワークボリュームなど所有者を変更できない場合は、必要なときだけ権限（mode）を変える。既存データを再帰chownしない。
- KasmVNCは `-select-de manual` と明示的なXFCE xstartupを使用。
- rclone設定は `/workspace/.private/rclone/rclone.conf`（ディレクトリ700、ファイル600）に保存し、studioの標準設定ディレクトリからリンクする。
- 設定がなければ `RCLONE_CONF_B64` から復元。既存の設定は常に優先し、トークン更新を再起動で巻き戻さない。復元用環境変数はデスクトップ起動前に解除。

設定はrcloneがトークンを書き戻せる必要がある。base64は暗号化ではない。rootやPod管理権限を持つ人から隠すものではない。

## 1. 現在のPodから安全に退避（Podを削除する前に）

現在のPodのstudio端末で `rclone config file` を実行し、使用中のパスだけを確認する。
rootで設定していた場合はroot端末でも確認する。`rclone config show` や `cat` で内容を表示しない。

Macの端末で、リポジトリ外の秘密保管先へSSHで転送する。以下の接続先・ポート・パスはRunPodのSSH接続情報と上記結果で置き換える。

```sh
mkdir -p "$HOME/.config/spirula-secrets"
chmod 700 "$HOME/.config/spirula-secrets"
(umask 077; scp -P SSH_PORT SSH_USER@SSH_HOST:/actual/path/rclone.conf "$HOME/.config/spirula-secrets/rclone.conf")
chmod 600 "$HOME/.config/spirula-secrets/rclone.conf"
```

SSHの接続先鍵を確認する。Web Terminalの出力をコピーして退避しない。ファイルもチャットへ貼らない。
暗号化済みrclone設定の場合は、暗号化パスワードも別の秘密保管先で保持する。

## 2. RunPod Secretsへ登録

Macで次を実行するとbase64値が画面に出ず、クリップボードに入る。

```sh
base64 < "$HOME/.config/spirula-secrets/rclone.conf" | tr -d '\n' | pbcopy
```

RunPodのSecrets画面で `spirula_rclone_b64` を作成し、値を貼り付ける。貼り付け後は `printf '' | pbcopy` でクリップボードを消す。
Podの環境変数を次のように設定する（実値をテンプレートに保存しない）。

```text
RCLONE_CONF_B64={{ RUNPOD_SECRET_spirula_rclone_b64 }}
VNC_PASSWORD={{ RUNPOD_SECRET_spirula_vnc_password }}
```

`spirula_vnc_password` も別途作成する。rclone設定が暗号化されている場合だけ `RCLONE_CONFIG_PASS` に別のRunPod Secretを参照させる。これはrclone実行にも必要なので解除しない。

Secretはビルド引数・DockerfileのENV・GitHub Actionsへ渡さない。`.dockerignore` はビルドに必要なファイルのみ許可する。Gitの除外設定だけでは漏えいを防げないため、秘密ファイルは最初からリポジトリ外に置く。

## 3. ビルドと新しいPod

1. 修正コードだけをGitHubに反映する。
2. GitHub Actionsの「Build Spirula RunPod」をRun workflowで実行する。
3. 成功したビルドのGHCR digestを控え、`ghcr.io/simizar/spirula-runpod@sha256:...` を新Podのイメージに指定する。latestのキャッシュを避ける。
4. 同じ永続ボリュームを `/workspace` に接続するか、新規ボリュームと上記Secretsを使用する。HTTPポート8444とGPUの設定は現在のPodと同じにする。
5. 現在のPodは検証完了まで保持する。イメージ再ビルドだけでは既存Podのファイルは更新されない。

`/workspace` が永続化されるのは使用するRunPodストレージの寿命の範囲内だけ。Pod削除後も必要ならNetwork Volume等とローカルバックアップを使う。Secretは更新されたトークンを自動保存しないので、終了前に最新設定を再退避し、必要に応じてSecretも更新する。

既存Podでこの起動スクリプトを使う場合、既存の `/home/studio/.config/rclone` が通常ディレクトリだと安全のため起動を中断する。まずローカルへ退避し、rclone処理を停止してから設定を移行する。動作中のPodでは起動スクリプトを再実行しない。

## 4. 新Podで検証（studio端末）

```sh
id
mkdir /workspace/.studio-write-check && rmdir /workspace/.studio-write-check
rclone version
rclone config file
rclone listremotes
```

上記のremote名を使って `rclone lsd 'REMOTE:'` を実行する（フォルダ名はチャットや公開ログに貼らない）。次にSpirula StudioとLichtFeld Studioを起動し、既知の処理でGPU動作を確認する。必要なら `vulkaninfo --summary` でGPUを確認する。最後に新Podを再起動して同じ確認を行う。

公開イメージから独立したクリーンな新Podでも、SecretsなしならDrive設定が存在しないことを確認する。現在のPodを `docker commit` して公開しない。
