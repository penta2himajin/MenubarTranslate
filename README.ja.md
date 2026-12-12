# MenubarTranslate

> Source: README.md @ 0ac3811
>
> [English](./README.md)

**ローカル完結**の macOS メニューバー翻訳アプリ。日本語 ↔ 英語を Apple Silicon 上で
完全にオンデバイス実行する。翻訳のための通信は一切外に出ない。

## ステータス

動作する。常駐/翻訳コア、2 つの推論エンジン（llama.cpp GGUF と MLX）、`mbt`
コンソールツール、SwiftUI メニューバーアプリまで実装済みで、テストで保護されている。

```bash
swift build
swift test
swift run mbt --dir ja-en "こんにちは"          # コンソール
swift run MenubarTranslateApp                  # メニューバーアプリ
```

モデルの取得（アプリ外、ADR 0010）と、`--engine llama` 用の xcframework ビルド:

```bash
./scripts/build-llama-xcframework.sh           # llama.cpp b9878 に固定
./scripts/fetch-model.sh                       # 既定: Gemma 4 E2B
./scripts/fetch-model.sh hy-mt3-1.8b           # Hy-MT3 1.8B (Q4_K_M)
```

ギアメニューの **Installed Models** に取得済みチェックポイントが並び、
**Choose Model…** では任意のローカル `.gguf` を選べる。選択はユーザー intent であり、
現在の重みを解放してから、次回の翻訳時に新しいモデルをロードする。既定は ADR 0012 の
Hy-MT3 比較が終わるまで Gemma 4 E2B のまま。

実エンジンにはローカルの重みが必要。`MBT_LLAMA_GGUF` / `MBT_MLX_DIR` で解決パスを
上書きできる。未指定ならアプリは
`~/Library/Application Support/MenubarTranslate/models/` を読み、開発時は
`models/weights/` にフォールバックする。重みが無くても `--engine fake` で常駐パス全体は
動き、重みに依存するテストは失敗ではなくスキップされる。

## 設計概要

- **モデル**: 固定ファイル名ではなくカタログ（ADR 0012）。**Gemma 4 E2B**
  （QAT `q4_0`、ディスク約 3.35 GB、Apache 2.0）が ADR 0009 による既定。
  **Hy-MT3 1.8B**（`Q4_K_M`、約 1.35 GB、Apache 2.0）が 2 つ目のエントリで、現在でも
  選択可能。既定にするかは ADR 0012 の残りの検証（footprint、人手キャリブレーション）が
  終わるまで未決定。どちらも llama.cpp / Metal で動作し、MLX は開発用パス
  （`--engine mlx`）のまま。
- **プロンプト方言はモデルメタデータで決まる**: `LlamaEngine` は
  `general.architecture` とチェックポイント自身の BOS トークン / chat template を読み、
  分類できないファミリは拒否する。
- **メモリ目標**: まず 8 GB 統合メモリ。16 GB 以上はより緩い常駐を許容。
- **常駐**: プロセスは生かしたまま、モデルの weight だけを退避・再ロードする
  「重みレベル常駐」。Metal/ランタイム初期化を償却する。コールド再ロードは約 0.5 秒。
- **退避**: idle timeout ∨ memory pressure で駆動。8 GB は既定で退避、16 GB の常駐は opt-in。
- **thrash 無し**: 退避は pressure/timeout に、ロードはユーザー intent のみに反応する。
  この非対称性が evict↔load 振動を排除し、二重ヒステリシスで補強する。
- **`Critical` pressure 時**: lean-load＋使用後即退避に加え、capability-gated で
  Apple のオンデバイス Translation framework にフォールバック。

詳細は `docs/architecture.md`、`docs/decisions/` の ADR、未検証タスクをまとめた
`docs/validation.md` を参照。

## 規約

本リポジトリは `penta2himajin/templates` の規約に従う: SSOT は `AGENTS.md`
（`CLAUDE.md` はそのシンボリックリンク）、ADR は `docs/decisions/`、Issue ベースの
セッションハンドオフ（`docs/handoff-protocol.md`）、エンジニアリング文書は英語のみ
（`docs/i18n-policy.md`）。

## ライセンス

MIT。詳細は `LICENSE` を参照。
