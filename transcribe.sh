#!/usr/bin/env bash
# Transcribe an audio file locally with Whisper (mlx-whisper, Apple Silicon).
# Usage: ./transcribe.sh <audio-file> [extra mlx_whisper options...]
#   <audio-file> can be a path, or just a file name in private/audio/.
# Output: private/transcripts/<audio-name>.{srt,vtt,json,tsv,txt}
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <audio-file> [extra mlx_whisper options...]" >&2
  exit 1
fi

audio="$1"
shift
if [[ ! -f "$audio" && -f "$here/private/audio/$audio" ]]; then
  audio="$here/private/audio/$audio"
fi
if [[ ! -f "$audio" ]]; then
  echo "File not found: $audio" >&2
  exit 1
fi

mkdir -p "$here/private/transcripts"

exec uvx --python 3.12 --from mlx-whisper mlx_whisper "$audio" \
  --model mlx-community/whisper-large-v3-turbo \
  --output-format all \
  --output-dir "$here/private/transcripts" \
  --verbose False \
  "$@"
