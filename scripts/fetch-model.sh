#!/usr/bin/env bash
# Fetch a supported GGUF checkpoint into Application Support.
#
# ADR 0010: model acquisition lives outside the app, so the shipped binary contains no
# HTTP client. This script pins the exact bytes each measurement refers to and verifies
# the SHA-256 before the app can use the file.
#
# Usage:
#   ./scripts/fetch-model.sh                 # the catalog default
#   ./scripts/fetch-model.sh hy-mt3-1.8b     # a specific catalog id
#   ./scripts/fetch-model.sh --list          # ids, sizes and licenses
#   ./scripts/fetch-model.sh --yes hy-mt3-1.8b   # skip the consent prompt
#
# Override the destination with MBT_MODELS_DIR (used by tests and CI).

set -euo pipefail

# Keep these pins in sync with src/App/ModelCatalog.swift.
# The default id must match ModelCatalog.defaultModel.id.
DEFAULT_MODEL="gemma4-e2b"
DEST_DIR="${MBT_MODELS_DIR:-$HOME/Library/Application Support/MenubarTranslate/models}"

model_spec() {
    case "$1" in
        gemma4-e2b)
            MODEL_NAME="Gemma 4 E2B (QAT q4_0)"
            MODEL_REPO="google/gemma-4-E2B-it-qat-q4_0-gguf"
            MODEL_REV="675cff42a74c774d6cb76f76d8eacb49b48c9b93"
            MODEL_FILE="gemma-4-E2B_q4_0-it.gguf"
            MODEL_SHA="fa401b55b07ee70a54c6dae3903c783a6e65064312529ea57175cb5f8dec6634"
            MODEL_SIZE="3,349,516,256"
            MODEL_LICENSE="Apache-2.0"
            ;;
        hy-mt3-1.8b)
            MODEL_NAME="Hy-MT3 1.8B (Q4_K_M)"
            MODEL_REPO="tencent/Hy-MT3-1.8B-GGUF"
            MODEL_REV="02969629feae5b30a9c084179517a5de188f8862"
            MODEL_FILE="Hy-MT3-1.8B-Q4_K_M.gguf"
            MODEL_SHA="bae6e591103654ff43ef0de7d1492f6e6df1f955505f6bb2cc52e86fc399a942"
            MODEL_SIZE="1,348,432,160"
            MODEL_LICENSE="Apache-2.0"
            ;;
        *)
            echo "unknown model id: $1" >&2
            echo "run '$0 --list' to see the catalog" >&2
            exit 2
            ;;
    esac
}

list_models() {
    echo "Supported models (default: $DEFAULT_MODEL)"
    echo
    for id in gemma4-e2b hy-mt3-1.8b; do
        model_spec "$id"
        printf '  %-14s %-26s %14s bytes  %s\n' "$id" "$MODEL_FILE" "$MODEL_SIZE" "$MODEL_LICENSE"
    done
    echo
    echo "Destination: $DEST_DIR"
}

ASSUME_YES=0
MODEL_ID=""
for arg in "$@"; do
    case "$arg" in
        --list|-l) list_models; exit 0 ;;
        --yes|-y) ASSUME_YES=1 ;;
        --help|-h)
            sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        -*)
            echo "unknown option: $arg" >&2
            exit 2
            ;;
        *)
            if [ -n "$MODEL_ID" ]; then
                echo "only one model id may be given" >&2
                exit 2
            fi
            MODEL_ID="$arg"
            ;;
    esac
done

MODEL_ID="${MODEL_ID:-$DEFAULT_MODEL}"
model_spec "$MODEL_ID"

TARGET="$DEST_DIR/$MODEL_FILE"
URL="https://huggingface.co/$MODEL_REPO/resolve/$MODEL_REV/$MODEL_FILE"

mkdir -p "$DEST_DIR"

if [ -f "$TARGET" ]; then
    echo "found $TARGET"
    echo "verifying sha256…"
    ACTUAL="$(shasum -a 256 "$TARGET" | awk '{print $1}')"
    if [ "$ACTUAL" = "$MODEL_SHA" ]; then
        echo "already installed and verified: $MODEL_NAME"
        exit 0
    fi
    echo "checksum mismatch: expected $MODEL_SHA, got $ACTUAL" >&2
    echo "the existing file is not the pinned artifact; remove it and re-run:" >&2
    echo "  rm '$TARGET'" >&2
    exit 1
fi

echo "Model:  $MODEL_NAME"
echo "Source: $MODEL_REPO @ $MODEL_REV"
echo "File:   $MODEL_FILE ($MODEL_SIZE bytes)"
echo "Dest:   $TARGET"
echo "License: $MODEL_LICENSE"
echo

if [ "$ASSUME_YES" -ne 1 ]; then
    if [ -t 0 ]; then
        printf 'Download this file now? [y/N] '
        read -r reply
        case "$reply" in
            y|Y|yes|YES) ;;
            *) echo "cancelled"; exit 0 ;;
        esac
    else
        echo "refusing to download without consent; re-run with --yes in a non-interactive shell" >&2
        exit 2
    fi
fi

echo "downloading (curl -C - resumes a partial transfer)…"
# -C - asks the server to resume. Hugging Face redirects to signed CDN URLs that expire,
# so every attempt re-resolves the canonical revision URL above. The digest below is what
# actually guarantees correctness if resume is unreliable.
curl -fL -C - --retry 3 --retry-delay 2 \
    -o "$TARGET.part" \
    "$URL"

echo "verifying sha256…"
ACTUAL="$(shasum -a 256 "$TARGET.part" | awk '{print $1}')"
if [ "$ACTUAL" != "$MODEL_SHA" ]; then
    echo "checksum mismatch: expected $MODEL_SHA, got $ACTUAL" >&2
    echo "removing the partial file; re-run to try again" >&2
    rm -f "$TARGET.part"
    exit 1
fi

mv "$TARGET.part" "$TARGET"
# Re-downloadable data should not grow Time Machine / iCloud backups (ADR 0010).
# The flag is advisory; macOS honours it for URL resources where it can.
xattr -w com.apple.metadata:com_apple_backup_excludeItem \
    com.apple.backupd "$TARGET" 2>/dev/null || true

echo "installed: $TARGET"
