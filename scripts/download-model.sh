#!/usr/bin/env bash
#
# Downloads a whisper.cpp ggml model into VoiceFlow's Application Support folder
# so the app can load it at launch.
#
# Usage:
#   ./scripts/download-model.sh            # downloads base.en (good default)
#   ./scripts/download-model.sh small.en   # a more accurate, slower model
#
# Available English models (smallest/fastest -> largest/most accurate):
#   tiny.en  base.en  small.en  medium.en
# Multilingual variants drop the ".en": tiny, base, small, medium, large-v3
#
set -euo pipefail

MODEL="${1:-base.en}"
FILE="ggml-${MODEL}.bin"
BASE_URL="https://huggingface.co/ggerganov/whisper.cpp/resolve/main"
DEST_DIR="${HOME}/Library/Application Support/VoiceFlow/models"
DEST="${DEST_DIR}/${FILE}"

echo "VoiceFlow model downloader"
echo "  model:       ${MODEL}"
echo "  destination: ${DEST}"
echo

mkdir -p "${DEST_DIR}"

if [[ -f "${DEST}" ]]; then
  echo "Model already exists. Delete it first to re-download."
  exit 0
fi

echo "Downloading ${FILE} ..."
curl -L --fail --progress-bar -o "${DEST}" "${BASE_URL}/${FILE}"

echo
echo "Done. Saved to:"
echo "  ${DEST}"
echo
if [[ "${MODEL}" != "base.en" ]]; then
  echo "NOTE: You chose a non-default model. Update AppState.defaultModelURL"
  echo "      (Sources/App/AppState.swift) to point at ggml-${MODEL}.bin,"
  echo "      then rebuild."
fi
