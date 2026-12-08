# Audio transcription

This folder turns audio recordings into text with timestamps. It uses
[Whisper](https://github.com/openai/whisper), a speech recognition model, through
[mlx-whisper](https://github.com/ml-explore/mlx-examples/tree/main/whisper), a version
made for Apple Silicon Macs.

Everything runs on this Mac. The audio is not uploaded anywhere.

> Note: this is **Whisper** (the model), not **Wispr Flow** (the dictation app).
> Wispr Flow cannot transcribe audio files.

## What you need

These are already installed on this Mac:

- An Apple Silicon Mac (M1 or later)
- `uv` (`brew install uv`)
- `ffmpeg` (`brew install ffmpeg`)

The first run downloads the model (about 1.6 GB) into
`~/.cache/huggingface/`. After that, no internet connection is necessary.

## Folders

All client data goes in the `private/` folder. Git ignores this folder, so its
files are never committed.

```
private/
├── audio/         ← put recordings here
└── transcripts/   ← the script writes transcripts here
```

## Transcribe a file

1. Put the audio file in `private/audio/`. Most formats work (MP3, M4A, WAV, MP4).
   Use a file name without the client's name, for example:

   ```bash
   mv ~/Downloads/recording.mp3 private/audio/client-A-session-01.mp3
   ```

2. Run the script. You can give only the file name:

   ```bash
   ./transcribe.sh client-A-session-01.mp3
   ```

   A progress bar shows in the terminal. A 1-hour recording takes about
   2 to 3 minutes on an M-series Mac.

3. Get the results from `private/transcripts/`:

   | File | Contents |
   |---|---|
   | `.srt`, `.vtt` | Subtitles with timestamps, for example `00:01:23,400 --> 00:01:27,900` |
   | `.json` | Segments with start and end times, for use in code |
   | `.tsv` | Start time, end time and text, one segment per row (times in milliseconds) |
   | `.txt` | Plain text, without timestamps |

## Check the quality

Run this command. It shows counts only, not the text of the transcript:

```bash
python3 check.py private/transcripts/client-A-session-01.json
```

| Result | What it means |
|---|---|
| `covers` | The start and end of the transcript. The end should be near the length of the audio. |
| `gaps over 30s` | Long parts with no text. Listen to the audio there; Whisper possibly skipped speech. |
| `no punctuation` | Segments with no punctuation or capital letters. See the fix below. |
| `possible loops` | The same line repeated 3 or more times, with the times (minutes:seconds). If the times are only seconds apart, Whisper possibly got stuck. Open the `.srt` at those times and compare with the audio. |

## Options

Add options after the file name:

```bash
./transcribe.sh session.mp3 --language en --word-timestamps True
```

| Option | Use it when |
|---|---|
| `--language en` | You know the language. This prevents wrong language detection. Use `hi` for Hindi. |
| `--condition-on-previous-text False` | Parts of the transcript have no punctuation or capital letters. Whisper copies the style of its earlier output, and this option stops that. |
| `--word-timestamps True` | You need a timestamp for each word, not only for each segment. |
| `--initial-prompt "..."` | The recording has names or special words. Example: `--initial-prompt "A conversation between Priya and Arjun about the Q3 budget."` |
| `--model mlx-community/whisper-large-v3-mlx` | You need the best accuracy. It is slower than the default `whisper-large-v3-turbo`. |

To see all options:

```bash
uvx --python 3.12 --from mlx-whisper mlx_whisper --help
```

### Test a short part first

To test settings on the first 5 minutes of a long recording, make a short copy:

```bash
ffmpeg -i private/audio/session.mp3 -t 300 -c copy private/audio/sample.mp3
./transcribe.sh sample.mp3
```

Delete `private/audio/sample.mp3` and `private/transcripts/sample.*` when you are done.

## Limits

- **No speaker labels.** The transcript does not show who is speaking. When two
  people speak quickly one after the other, both can be in the same segment.
  [WhisperX](https://github.com/m-bain/whisperX) can add speaker labels, but it needs
  more setup.
- **Some segments are long** (up to about 20 seconds). Use `--word-timestamps True`
  for more exact times.
- **Some words are wrong.** Whisper can mishear uncommon words. Read the transcript
  before you use it.

## Privacy

Client recordings and transcripts are confidential. Follow these rules:

1. **Do not put client names in file names.** Use a code, for example `client-A`.
   File names show in terminal history, logs and search results.
2. **Do not show transcript text to an AI assistant** (such as Claude Code)
   unless you agree to send that text to the assistant's company. Use `check.py`,
   which shows only counts.
3. **Delete test files** (sample clips and their transcripts) when you are done.
4. **Delete the original** in Downloads, in the recording app, or in cloud storage
   if you do not need it there.
5. **Exclude this folder from Spotlight** if necessary: System Settings → Spotlight →
   Search Privacy → add the `private/` folder.

When Claude Code helps with a transcription, it keeps a log of the conversation in
`~/.claude/projects/<folder-name>/`. If you showed it transcript text, quit
the session and delete that session's `.jsonl` file.
