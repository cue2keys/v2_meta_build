# v2_meta_build

くっつきー2の開発を行うためのメタリポジトリです。
ビルドに関連する他のリポジトリを取得し、一括でビルドを行います。

## 必要なもの

- `just`
- `flatc`
- `git`
- `flatcc`
- その他、ビルドツール（適宜メッセージを見て確認ください）

## セットアップ

```sh
git submodule update --init --recursive
mkdir -p v2_flatcc_schema/vendor
git clone --depth 1 https://github.com/dvidelabs/flatcc.git v2_flatcc_schema/vendor/flatcc
make -C v2_flatcc_schema/vendor/flatcc
```

## ビルド

```sh
just schema-sync && just build-local all
```

QMK FWのリリースビルド

```sh
just build-local qmk cue2keys default release
```
