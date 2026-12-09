#!/usr/bin/env bash
# Transcribe audio files locally with Whisper (mlx-whisper, Apple Silicon).
#
# Usage:
#   ./transcribe.sh [options...]               transcribe every file in private/inbox/
#   ./transcribe.sh <file> [options...]        transcribe one file (in private/inbox/, or any path)
#   ./transcribe.sh <name> [options...]        transcribe a finished recording again (private/<name>/)
# Options are passed to mlx_whisper, for example: --language en
#
# For each recording, the result is:
#   private/<name>/<name>.<ext>        the audio, moved here only after a successful transcription
#   private/<name>/transcripts/        <name>.{srt,vtt,json,tsv,txt}
#   private/<name>/info.json           original file name, and when and how it was transcribed
# <name> is the original file name in kebab case: "Client A, Oct 9.wav" -> client-a-oct-9
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
private="$here/private"
inbox="$private/inbox"
model="mlx-community/whisper-large-v3-turbo"
mkdir -p "$inbox"

slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | LC_ALL=C sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

# Run the mlx_whisper CLI with two changes:
#   1. print each step that runs before the progress bar (they can take a while)
#   2. a progress bar in audio time (done / total, time left, speed), not "frames"
# --verbose False keeps the bar on and the transcript text off the screen.
# Usage: run_whisper <audio> <output-dir> <output-name> [options...]
run_whisper() {
  local audio="$1" out_dir="$2" out_name="$3"
  shift 3
  uvx --python 3.12 --from mlx-whisper python - "$audio" \
    --model "$model" \
    --output-format all \
    --output-dir "$out_dir" \
    --output-name "$out_name" \
    --verbose False \
    "$@" <<'PY'
import sys
import time
import types

import tqdm

print("Loading libraries...", file=sys.stderr, flush=True)
import mlx_whisper.cli  # noqa: E402

# mlx_whisper.transcribe is the function; the module is in sys.modules.
tr = sys.modules["mlx_whisper.transcribe"]
FRAMES_PER_SECOND = 100  # mlx_whisper reports progress in 10 ms mel frames


def say(message):
    print(message, file=sys.stderr, flush=True)


def step(message, func):
    def wrapper(*args, **kwargs):
        say(message)
        t0 = time.monotonic()
        result = func(*args, **kwargs)
        say(f"  ({time.monotonic() - t0:.1f}s)")
        return result
    return wrapper


def decode_audio(*args, **kwargs):
    mel = step("Decoding audio...", original_mel)(*args, **kwargs)
    if "--language" not in sys.argv:
        say("Detecting language...")
    return mel


class AudioTimeBar(tqdm.tqdm):
    def __init__(self, *args, **kwargs):
        kwargs["bar_format"] = (
            "{percentage:3.0f}%|{bar}| {audio_done} / {audio_total} audio"
            " [{elapsed} elapsed, {remaining} left, {speed}]"
        )
        say("Transcribing...")
        super().__init__(*args, **kwargs)

    @property
    def format_dict(self):
        d = super().format_dict
        done = d["n"] / FRAMES_PER_SECOND
        total = (d["total"] or 0) / FRAMES_PER_SECOND
        d["audio_done"] = tqdm.tqdm.format_interval(done)
        d["audio_total"] = tqdm.tqdm.format_interval(total)
        d["speed"] = f"{done / d['elapsed']:.0f}x realtime" if d["elapsed"] else "?x realtime"
        return d


tr.ModelHolder.get_model = step("Loading model (the first run downloads it)...", tr.ModelHolder.get_model)
original_mel = tr.log_mel_spectrogram
tr.log_mel_spectrogram = decode_audio
tr.tqdm = types.SimpleNamespace(tqdm=AudioTimeBar)

sys.argv = ["mlx_whisper"] + sys.argv[1:]
mlx_whisper.cli.main()
PY
}

# Create or update private/<name>/info.json.
# Usage: write_info <info-file> <original-name> [options...]
write_info() {
  python3 - "$model" "$@" <<'PY'
import datetime
import json
import os
import sys

model, path, original, *options = sys.argv[1:]
info = json.load(open(path)) if os.path.exists(path) else {"original_name": original}
info["transcribed_at"] = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
info["model"] = model
info["options"] = options
with open(path, "w") as f:
    json.dump(info, f, indent=2, ensure_ascii=False)
    f.write("\n")
PY
}

# Transcribe a new file and move it into private/<name>/.
# Usage: transcribe_new <audio-file> [options...]
transcribe_new() {
  local src="$1"
  shift
  local base ext name dir
  base="$(basename "$src")"
  ext=""
  [[ "$base" == *.* ]] && ext=".$(printf '%s' "${base##*.}" | tr '[:upper:]' '[:lower:]')"
  name="$(slugify "${base%.*}")"
  if [[ -z "$name" ]]; then
    echo "Cannot make a folder name from: $base" >&2
    return 1
  fi
  dir="$private/$name"
  if [[ -e "$dir" ]]; then
    echo "Skipped \"$base\": private/$name/ already exists." >&2
    echo "  Rename the file, or to transcribe it again: ./transcribe.sh $name" >&2
    return 1
  fi

  echo "=== $base -> private/$name/" >&2
  mkdir -p "$dir/transcripts"
  # mlx_whisper prints errors but still exits 0, so check for the output file.
  if ! run_whisper "$src" "$dir/transcripts" "$name" "$@" || [[ ! -s "$dir/transcripts/$name.json" ]]; then
    rm -rf "$dir"
    echo "Failed: \"$base\" was not moved." >&2
    return 1
  fi
  write_info "$dir/info.json" "$base" "$@"
  mv "$src" "$dir/$name$ext"
  echo "Done: private/$name/" >&2
}

# Transcribe a finished recording again, replacing its transcripts.
# Usage: transcribe_again <name> [options...]
transcribe_again() {
  local name="$1"
  shift
  local dir="$private/$name" audio="" f
  for f in "$dir/$name".*; do
    [[ -f "$f" ]] && audio="$f" && break
  done
  if [[ -z "$audio" ]]; then
    echo "No audio file found in private/$name/" >&2
    return 1
  fi
  echo "=== private/$name/ (again)" >&2
  mkdir -p "$dir/transcripts"
  run_whisper "$audio" "$dir/transcripts" "$name" "$@"
  write_info "$dir/info.json" "$(basename "$audio")" "$@"
  echo "Done: private/$name/" >&2
}

# No file given: transcribe everything in the inbox.
if [[ $# -eq 0 || "$1" == --* ]]; then
  files=()
  for f in "$inbox"/*; do
    [[ -f "$f" ]] && files+=("$f")
  done
  if [[ ${#files[@]} -eq 0 ]]; then
    echo "private/inbox/ is empty. Put audio files there, then run this again." >&2
    exit 0
  fi
  failed=0
  for i in "${!files[@]}"; do
    echo "--- File $((i + 1)) of ${#files[@]}" >&2
    transcribe_new "${files[$i]}" "$@" || failed=$((failed + 1))
  done
  echo "Finished: $((${#files[@]} - failed)) done, $failed failed or skipped." >&2
  [[ $failed -eq 0 ]]
  exit
fi

target="$1"
shift
if [[ -f "$target" ]]; then
  transcribe_new "$target" "$@"
elif [[ -f "$inbox/$target" ]]; then
  transcribe_new "$inbox/$target" "$@"
elif [[ -d "$private/$target" && "$target" != "inbox" ]]; then
  transcribe_again "$target" "$@"
else
  echo "Not found: $target" >&2
  echo "Give a file in private/inbox/, a path to a file, or a folder name in private/." >&2
  exit 1
fi
