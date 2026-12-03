# 利用側で管理する派生イメージ

[English](derived-images.md)

Kaliの署名付きパッケージ以外のツールを、利用側の派生イメージへ追加する手順です。標準プロファイルは変更しません。導入はビルド時に行い、最後にUID 1000へ戻します。実行時のroot filesystemは読み取り専用にします。以下は作成用のひな型で、特定の外部ツールのバージョンを組み合わせて動作検証したものではありません。用途に合うバージョンを選び、検証してください。

## 親イメージの選択と固定

オフラインメモリー解析には `forensics`、BBOTには `web`、Playwright CLIには `browser` を使います。[リリース検証手順](releases.md)に従い、`release-set.json` から対象CPUの親digestを取得してください。`ASRC_IMAGE` には `ghcr.io/hayaenfj/asrc@sha256:...` 形式の完全な参照を設定します。記録する親は可変タグではなくdigestで固定します。

各例はASRCのソースツリーの外に、それぞれ独立した作業ディレクトリを作って実行してください。依存関係のlockは、親と同じCPU・Python/NodeバージョンのLinuxビルド環境で生成し、利用側のリポジトリに保存します。対応するCPUごとに生成・検証してください。Podmanの代わりにDockerも使えます。

## Pythonツール：Volatility 3またはBBOT

[Volatility 3](https://github.com/volatilityfoundation/volatility3#installing)と[BBOT](https://www.blacklanternsecurity.com/bbot/Stable/)は専用のPython仮想環境に導入できます。対応するビルド環境で `TOOL` を `volatility3` または `bbot`、`TOOL_VERSION` を確認済みの具体的なバージョンに設定します。[pip-tools](https://pip-tools.pypa.io/en/stable/)で間接依存とハッシュも固定します。

```sh
: "${TOOL:?Set volatility3 or bbot}" "${TOOL_VERSION:?Set an exact version}"
printf '%s==%s\n' "$TOOL" "$TOOL_VERSION" > requirements.in
python3 -m venv .lockenv
.lockenv/bin/python -m pip install pip-tools
.lockenv/bin/pip-compile --generate-hashes --output-file requirements.lock requirements.in
```

lock生成ツールのバージョンもビルド入力として記録し、取得元とハッシュを確認してください。`requirements.lock` と同じディレクトリに、次を `Dockerfile.python` として保存します。

```dockerfile
ARG ASRC_IMAGE
FROM ${ASRC_IMAGE}
USER 0:0
COPY requirements.lock /opt/asrc-extra/requirements.lock
RUN python3 -m venv /opt/asrc-extra/venv \
 && /opt/asrc-extra/venv/bin/python -m pip install --no-cache-dir \
      --require-hashes --only-binary=:all: -r /opt/asrc-extra/requirements.lock \
 && /opt/asrc-extra/venv/bin/python -m pip freeze --all \
      > /usr/local/share/asrc/python-packages.txt
ENV PATH="/opt/asrc-extra/venv/bin:${PATH}"
USER 1000:1000
WORKDIR /work
```

この例はwheelのみを受け付けるため、対象環境向けのwheelがない依存ではビルドが失敗します。ソースビルドが必要な場合は、別のビルダーでビルド依存も固定し、確認済みwheelとハッシュを準備してください。制限を外すだけでは、分離ビルド環境の依存まで固定したことにはなりません。

```sh
: "${ASRC_IMAGE:?Set the verified parent digest}"
podman build --build-arg ASRC_IMAGE="$ASRC_IMAGE" \
  -f Dockerfile.python -t asrc:python-extra .
podman run --rm --read-only --network none --cap-drop ALL \
  --security-opt no-new-privileges --pids-limit 256 --memory 2g \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m asrc:python-extra vol --help
```

BBOTでは、BBOT用のlockで同じ手順を使い、確認コマンドを `vol --help` から `bbot --help` に替えます。helpの成功で確認できるのは起動までです。

Volatilityでは、解析するOSに対応するシンボルテーブルとプラグインを事前に取得し、バージョン・ハッシュを記録します。シンボルとメモリーダンプは読み取り専用でマウントし、結果とキャッシュは `/work` に出力します。`vol` に `--offline`、`--symbol-dirs /symbols`、`--cache-path /work/cache` を指定し、代表的なダンプとプラグインをネットワークなしで検証してください。この手順が追加するのはオフライン解析機能です。稼働中ホストのメモリー取得やカーネルドライバーの導入手順は含みません。

BBOTでは、使うモジュール・presetを先に決めます。Pythonパッケージだけでは、すべてのモジュール用実行ファイル・データ・システム依存は揃いません。固定したBBOTリリースの要件を確認し、Kaliで提供される依存はASRCの `--add` で追加したうえで、その親を固定します。残る依存やデータは取得元を確認して派生イメージのビルド時に配置します。BBOTのhome・出力先は書き込み可能な `/work` 配下へ設定し、API認証情報は実行時に渡してください。実際のスキャンでは [`--no-deps`](https://www.blacklanternsecurity.com/bbot/Stable/scanning/advanced/) で依存インストーラーを無効にします。sudoや実行時ダウンロードに頼らず、選択したモジュールを認可済みのローカルfixtureで検証してください。`bbot --help` だけではモジュールの準備完了は確認できません。

## Playwright CLI

Node.js、npm、`/usr/bin/chromium-headless-shell` を持つ `browser` を親にします。選んだCLIのNode要件も確認してください。[上流の導入手順](https://playwright.dev/agent-cli/installation)では、現在Node 20以上を要求しています。`PLAYWRIGHT_CLI_VERSION` に確認済みの具体的なバージョンを設定し、対応するビルド環境で `package.json` と `package-lock.json` を生成します。

```sh
: "${PLAYWRIGHT_CLI_VERSION:?Set an exact version}"
npm init -y
npm install --package-lock-only --save-exact "@playwright/cli@$PLAYWRIGHT_CLI_VERSION"
```

次を `Dockerfile.playwright` として保存します。[`npm ci`](https://docs.npmjs.com/cli/v11/commands/npm-ci/) で新たなバージョン解決をせず、lockから導入します。選んだリリースがインストールスクリプトを必要とする場合は、内容を確認してから `--ignore-scripts` の変更を判断してください。

```dockerfile
ARG ASRC_IMAGE
FROM ${ASRC_IMAGE}
USER 0:0
COPY package.json package-lock.json /opt/asrc-playwright/
RUN cd /opt/asrc-playwright \
 && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm ci --omit=dev --ignore-scripts \
 && npm ls --all --json > /usr/local/share/asrc/npm-packages.json \
 && npm cache clean --force
ENV PATH="/opt/asrc-playwright/node_modules/.bin:${PATH}"
USER 1000:1000
WORKDIR /work
```

次を `playwright.json` に保存し、`open` 時に `--config=/work/playwright.json` で指定します。実行ファイルの選択とsandbox設定は[設定リファレンス](https://playwright.dev/agent-cli/configuration)を参照してください。

```json
{
  "browser": {
    "browserName": "chromium",
    "launchOptions": {
      "executablePath": "/usr/bin/chromium-headless-shell",
      "headless": true,
      "chromiumSandbox": true
    }
  }
}
```

```sh
: "${ASRC_IMAGE:?Set the verified browser parent digest}"
podman build --build-arg ASRC_IMAGE="$ASRC_IMAGE" \
  -f Dockerfile.playwright -t asrc:playwright .
podman run --rm --read-only --network none --cap-drop ALL --cap-add SYS_CHROOT \
  --security-opt no-new-privileges --pids-limit 256 --memory 2g \
  --tmpfs /tmp:rw,noexec,nosuid,size=256m -v "$PWD:/work:rw" \
  asrc:playwright sh -c \
  'playwright-cli open about:blank --config=/work/playwright.json && playwright-cli close'
```

作業ディレクトリはUID 1000で書き込めるようにしてください。複数コマンドにまたがるセッションは同じ稼働中コンテナー内で実行します。別々の `podman run --rm` ではブラウザープロセスは引き継がれません。ローカルページのJavaScriptやスクリーンショットも検証してください。

ASRCのChromiumはPlaywrightがバージョンを対応させたブラウザーとは異なるため、固定した組み合わせの互換性確認が必要です。互換性がない場合は、対応する確認済みブラウザーと依存をビルド時に用意してください。動作させるために実行時の `install` / `install-browser` やパッケージ取得、sandbox無効化、`--privileged` を使わないでください。

## ベンダー製・自作の .deb の追加

別ディレクトリに、確認済みで対象CPUに対応する `tool.deb` と、信頼できる `tool.deb.sha256` を置きます。ハッシュ一覧のファイル名欄は `tool.deb` にしてください。ベンダー署名など、出所の検証は別途行います。自分で計算したチェックサムだけでは発行元の信頼性は確認できません。.debのmaintainer scriptはビルド時にrootで動くため、パッケージを先に確認してください。

次を `Dockerfile.deb` として保存します。ASRCの導入ヘルパーを使って、署名付きKaliリポジトリでの依存解決、サービス起動の抑止、setid・file capabilityの除去、Debianパッケージ台帳の再生成を行います。ローカルの `.deb` 自体はKaliのリポジトリ署名では認証されません。

```dockerfile
ARG ASRC_IMAGE
FROM ${ASRC_IMAGE}
USER 0:0
COPY tool.deb tool.deb.sha256 /opt/asrc-extra/deb/
RUN set -eu; cd /opt/asrc-extra/deb; \
    sha256sum -c tool.deb.sha256; \
    printf '/opt/asrc-extra/deb/tool.deb\n' > /usr/local/share/asrc/build-packages; \
    sh /usr/local/lib/asrc/install-component.sh custom-deb; \
    jq --arg hash "$(sha256sum /usr/local/share/asrc/packages.tsv | cut -d ' ' -f 1)" \
      '.packages_sha256=$hash | .variant="custom"' \
      /usr/local/share/asrc/identity.json > /usr/local/share/asrc/identity.new.json; \
    mv /usr/local/share/asrc/identity.new.json /usr/local/share/asrc/identity.json
USER 1000:1000
WORKDIR /work
```

`podman build --build-arg ASRC_IMAGE="$ASRC_IMAGE" -f Dockerfile.deb -t asrc:vendor-tool .` でビルドし、ASRCのチェックアウトから `ASRC_ENGINE=podman scripts/smoke.sh asrc:vendor-tool` を実行します。`packages.tsv` と一緒にidentity内のハッシュも更新しなければsmokeに失敗します。この例では `variant` をcustomにします。それ以外の継承した来歴情報は親を表します。

パッケージのチェックサムと出所を利用側の証拠に残し、追加ツールの機能も検証してください。APTで依存解決に失敗した場合に、`--allow-unauthenticated` や `dpkg --force-*` で検証を迂回しないでください。

## 追加レイヤーの記録と検証

ASRCのパッケージ台帳・copyrightと、追加ツールのライセンス文書を保持します。上記のPython/npm台帳は `packages.tsv` を補完します。`packages.tsv` に載るのはDebianパッケージだけです。継承した `asrc-info` は親の情報であり、追加レイヤーの内容や検証結果を証明するものではありません。親digest、lock、外部成果物のハッシュ、追加ツールの台帳、派生イメージのdigestを利用側のビルド記録に残してください。Debianパッケージを追加した場合は、その台帳更新とハードニングも行います。

最終的な派生イメージをスキャンし、親のsmoke・conformanceに加え、追加ツールの代表的な利用手順を対象CPUごとに検証します。親のattestationは派生レイヤーを対象にしていません。選択した親について記載されているリリース・脆弱性精査の制限も引き続き適用されます。
