# ASRC — Agent Security Runtime Container

[English](README.md)

ASRCは、AIセキュリティエージェント向けのOCIランタイムイメージです。KaliのCLIツールを提供します。デスクトップ、人間向けログイン環境、組み込みエージェント、実行中のパッケージ追加機能は含みません。通常は非rootで実行し、必要な場合だけ `full` の単一コマンドにrootと限定したcapabilityを明示的に許可します。

呼び出し側が認可、対象範囲、認証情報、ネットワーク制御、コマンド履歴、証拠を管理します。Shirubekiなどの利用側は、ASRCを親にした派生イメージにエージェントを追加できます。DeepTeamやPyRITなどのLLMレッドチーム基盤、プロバイダーSDK、モデル認証情報、シナリオ、評価データはASRCの外側で管理します。

## 開発状況

ASRCは開発プレビューです。GitHub Actionsでネイティブamd64/arm64のCIと、週次・手動起動のGHCR公開を行います。[初回のホステッドCI](https://github.com/hayaenfj/ASRC/actions/runs/46842170526)では、全10組のビルド・smokeが成功しました。タグ、digest固定、来歴証明の検証、現時点の制限は[CI・イメージ公開手順](docs/releases.md)を参照してください。

| 環境 | ビルド | smoke |
| --- | --- | --- |
| ネイティブarm64（Podman） | 全5プロファイル成功 | 全5プロファイル成功 |
| ネイティブamd64（Podman、GitHub Actions） | 全5プロファイル成功 | 全5プロファイル成功 |
| arm64上のQEMUによるamd64実行 | 全5プロファイル成功 | core・web・forensics成功。browser・fullはChromium sandbox起動で失敗 |

QEMU環境では、ブラウザー検証に必要なuser namespace操作が失敗しました。GitHub Actionsのネイティブamd64では、同じsmokeが成功しています。browser/fullを評価する際も、記載したsandbox要件を維持してください。[amd64検証記録](docs/amd64-verification.md)と[実装状況](docs/implementation-progress.md)に詳細を記録しています。

## プロファイル

| プロファイル | 用途 | 内容 |
| --- | --- | --- |
| `core` | 再利用する基本環境 | TLS、DNS/HTTP、Git、jq、ripgrep、Python |
| `web` | Webアプリケーション調査 | coreと偵察・スキャナーCLI |
| `browser` | ブラウザーを使う調査 | webとNode.js、Chromium headless shell |
| `forensics` | オフライン証拠解析 | coreとディスク、ファイル、メタデータ、パケット解析CLI |
| `full` | 明示的に選択する全機能環境 | browser、forensicsとMetasploit、ExploitDB、Hydra、Masscan、SecLists |

サイズはKali rollingの更新とCPUアーキテクチャによって変わります。2026-12-01のarm64実測では、Kaliベースは約148 MB、coreは約370 MB、webは約844 MB、browserは約1.70 GB、forensicsは約706 MBでした。fullはこれらより大きくなります。利用時には実際にビルドしたイメージを測定してください。

webにはnmap、nuclei、httpx、subfinder、katana、ffuf、dalfox、sqlmapなどが含まれます。forensicsにはThe Sleuth Kit、EWF、YARA、バイナリ・メタデータ解析、ファイル復元、パケット解析ツールが含まれます。標準パッケージにはKaliの署名付きパッケージを使います。製品固有サービス、MCPサーバー、レポートヘルパー、エージェントは追加しません。

専用メモリー解析基盤、BBOT、Playwright CLIは、必要なものすべてがKaliの署名付きパッケージとして提供されているわけではないため、標準プロファイルには含めていません。必要な利用側が固定した派生レイヤーで追加します。

fullは、認可された環境で攻撃成立と修正効果を検証するためのツールを含みます。対象範囲、承認、外向き通信、速度制限、記録の保持は呼び出し側が制御します。

`kali-linux-core` や `kali-linux-headless` のような広範なメタパッケージは使いません。SSH、sudo、人間向けログイン環境、サーバーパッケージの導入を避けるためです。fullにはMetasploitの依存としてPostgreSQLが含まれますが、サービスの自動起動を抑止し、ポートを公開しません。

## 公開プレビューイメージ

`ghcr.io/hayaenfj/asrc` でamd64・arm64向けイメージをpublic公開しています。[GitHub Releases](https://github.com/hayaenfj/ASRC/releases)からプロファイルとリリースを選んでください。例えば、次の検証済みプレビューを取得できます。

```sh
podman pull ghcr.io/hayaenfj/asrc:web-2026.12.02-322545d-r46857678678a1
```

対応する `release-set.json` に全プロファイルとプラットフォームのdigestを記録しています。[来歴証明](docs/releases.md)を検証し、調査ではdigestを固定してください。GitHub ActionsはPRとpushを検証します。週次公開は月曜03:17 UTC（12:17 JST）で、手動起動も可能です。新しいリリースにはパッケージSBOMの証明、結果報告型の脆弱性スキャン、代表的なローカル機能テストを含めます。[検証範囲と制限](docs/conformance-and-scanning.md)を確認してください。Kaliの脆弱性データ対応付けは未検証のため、検出0件は安全性の証明ではありません。

## ビルドと検証

ホスト側にはGit、Make、jq、POSIX shellと標準Unixツール（`shasum` を含む）が必要です。ビルド・実行にはLinuxコンテナー用のPodmanまたはDockerエンジンを起動します。`make check` だけならエンジンは不要です。macOS／Windowsでは先にエンジンのLinux VMを起動し、イメージとビルド中間層を置く空き容量を確保してください。上記のイメージ容量はビルド時の最大必要容量ではありません。browser/fullの実行にはChromium sandbox用の非特権user namespaceも必要です。検証済みエンジンはPodmanで、Dockerは未検証です。リリース検証にはネイティブamd64/arm64を使います。

```sh
make build-web
make smoke-web
make build-browser
make smoke-browser
make build-forensics
make smoke-forensics
```

Podmanを使う場合は `ASRC_ENGINE=podman` または `make ENGINE=podman` を指定します。UIDは1000です。setuid/setgidビットとファイルcapabilityを取り除きます。基本smokeは読み取り専用root filesystemですべてのcapabilityを落として実行し、必要なプロファイルだけ下記の例外を使います。

継承関係の正本は `profiles/profiles.tsv` です。各行には親と追加分だけを記録します。構成は `core -> web -> browser -> full` と `core -> forensics` で、`make check` がDockerfileとの一致を検査します。

`--platform linux/amd64` または `linux/arm64` でビルド対象を指定できます。環境変数 `ASRC_PLATFORM` でも指定できます。指定時の既定タグは `asrc:core-amd64` のように分かれ、明示的な `--tag` はそのまま使います。smokeはイメージのアーキテクチャと内部の識別情報を照合し、そのプラットフォームで実行します。異なるCPUでの実行には既存のエミュレーターが必要です。エミュレーションの結果はネイティブでのリリース検証とは区別します。

```sh
ASRC_ENGINE=podman scripts/build.sh --profile core --platform linux/amd64
ASRC_ENGINE=podman scripts/smoke.sh asrc:core-amd64 core
```

## ツールの追加

ローカルビルドは既定で公式Kali rollingを使います。既知のベースを使う場合は、`scripts/build.sh` の実行時に `ASRC_KALI_IMAGE=docker.io/kalilinux/kali-rolling@sha256:...` を設定します。固定するのはベースイメージだけで、キャッシュが使われないインストール段階のAPTは現在のrollingパッケージを解決します。同一環境を再利用するには完成イメージのdigestを保存してください。ベースdigestだけで過去のパッケージを固定できるわけではありません。

追加パッケージはビルド時に導入します。複数指定する場合は `--add amass --add dnsrecon` のように `--add` を繰り返します。

```sh
scripts/build.sh --profile web --add amass --tag asrc:web-amass
scripts/smoke.sh asrc:web-amass
```

`--add` には独自の `--tag` が必須です。標準のローカルプロファイルタグは上書きできません。パッケージ名を検証し、Kaliの署名付きリポジトリで解決します。エージェントが不足パッケージを要求しても、イメージを変更するのは外部のビルダーです。

メモリー解析ツール（Volatility 3の例）、BBOT、Playwright CLIの追加方法は[派生イメージの作成手順](docs/derived-images.ja.md)を参照してください。依存関係の固定、ビルド時の導入、非root実行、追加レイヤーの検証を説明しています。

独自の `.deb` は、利用側が管理する派生Dockerfileでビルド時に追加できます。そのレイヤーの署名・出所、依存解決、ハードニング、機能検証、台帳更新は利用側の責任です。ASRCの標準ビルダーによる検証結果は、その追加レイヤーを保証しません。過去のrollingパッケージが入手できる保証はありません。

`/usr/local/share/asrc/packages.tsv` にインストール済みパッケージとバージョン、`/usr/local/share/asrc/profile` にプロファイルを記録します。ライセンス表記は `/usr/share/doc/*/copyright` に保持します。

```sh
podman run --rm asrc:web asrc-info --json
podman run --rm asrc:web asrc-info --packages
```

JSONにはソースrevision、契約ハッシュ、Kaliベースdigest、アーキテクチャ、追加パッケージ、パッケージ台帳のハッシュを記録します。未コミット変更があるローカルビルドにはdirty印が付きます。外部のイメージdigestが内容識別の正本です。

## 実行時の契約

検証済みdigestで固定し、取得済みのイメージを非root・ネットワークなしで実行する例です。

```sh
: "${ASRC_IMAGE:?Set the verified image digest}"
mkdir -p work
podman run --rm --read-only --network none --cap-drop ALL \
  --security-opt no-new-privileges --pids-limit 256 --memory 2g \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m -v "$PWD/work:/work:rw" \
  "$ASRC_IMAGE" sh -c 'asrc-info --json > /work/runtime.json'
```

マウント先はコンテナーのUID 1000で書き込める必要があります。Linuxのrootless Podmanでは [`--userns=keep-id:uid=1000,gid=1000`](https://docs.podman.io/en/latest/markdown/podman-run.1.html) で呼び出し元をそのUID/GIDへ対応させられます。VMや他エンジンでは対応が異なる場合があります。証拠は別途、例えば `-v "$PWD/evidence:/evidence:ro"` で読み取り専用にします。SELinux環境では、専用の非共有マウントに `:Z` によるラベル付けも必要な場合があります。

HOME・キャッシュを含む `/tmp` はコンテナー終了時に消えるため、残す結果は `/work` へ保存します。entrypointは渡されたコマンドを実行し、終了コードを返します。コマンド省略時は `asrc-info` を表示します。外部通信するツールでは `--network none` を利用側が制御するネットワークに替えてください。ASRC自体は対象範囲を制御しません。

- エージェントが実行するコマンドをコンテナーのコマンドとして渡します。
- 書き込み先として `/work` をマウントします。
- 通常はUID 1000、読み取り専用root filesystem、容量制限付き `/tmp`、`no-new-privileges`、全capability削除、プロセス・メモリー制限、明示的なネットワーク制御を使います。
- browserはChromiumのプロセスsandboxに `SYS_CHROOT` だけを追加します。`SYS_ADMIN` と `--no-sandbox` は不要です。
- forensicsはcapabilityを追加せずUID 1000で実行します。原本証拠は読み取り専用でマウントし、生成物は `/work` に出力します。
- fullの能動的な検証では、必要なコマンドだけUID 0に切り替え、必要に応じて `NET_RAW` と `NET_ADMIN` を追加できます。`--privileged`、ホストnamespace、コンテナーエンジンsocket、広範なホストマウントは使いません。
- 認証情報は実行時に渡します。イメージに埋め込みません。
- 調査に使ったイメージdigestを固定して記録します。

隔離した検証用ネットワークでの例です。

```sh
podman run --rm --user 0:0 --read-only \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m \
  --cap-drop ALL --cap-add NET_RAW --cap-add NET_ADMIN \
  --security-opt no-new-privileges --network lab \
  asrc:full nmap -sS target
```

ASRCのソースコードはMITライセンスです。Kaliと導入ツールにはそれぞれのライセンスが適用されます。
