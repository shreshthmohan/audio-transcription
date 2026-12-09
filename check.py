"""Check the quality of a transcript without printing any of its text.

Usage: python3 check.py private/<name>/transcripts/<name>.json
"""

import json
import sys

segments = json.load(open(sys.argv[1]))["segments"]
real = [s for s in segments if s["text"].strip()]

print(f"segments:        {len(segments)}")
print(f"empty segments:  {len(segments) - len(real)}")
print(f"words:           {sum(len(s['text'].split()) for s in real)}")
print(f"covers:          {real[0]['start']:.0f}s to {real[-1]['end']:.0f}s")

gaps = [(a["end"], b["start"]) for a, b in zip(real, real[1:]) if b["start"] - a["end"] > 30]
print(f"gaps over 30s:   {len(gaps)}", [f"{a:.0f}s-{b:.0f}s" for a, b in gaps])

unpunctuated = [
    s for s in real
    if len(s["text"].split()) > 4
    and not any(c in s["text"] for c in ".,?!")
    and s["text"] == s["text"].lower()
]
print(f"no punctuation:  {len(unpunctuated)} of {len(real)} segments")

# A segment text that repeats many times can mean Whisper got stuck in a loop.
# Short words like "Yeah." repeating is normal; long repeated lines are not.
times = {}
for s in real:
    t = s["text"].strip()
    if len(t.split()) > 4:
        times.setdefault(t, []).append(s["start"])
loops = [v for v in times.values() if len(v) >= 3]
print(f"possible loops:  {len(loops)} long lines repeated 3+ times")
for v in loops:
    print("                 at", ", ".join(f"{int(t // 60)}:{int(t % 60):02d}" for t in v))
