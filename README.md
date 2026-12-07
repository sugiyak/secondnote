# SecondNote

A Mac app that turns a meeting into a transcript with speakers, a summary, decisions and action items.
Everything happens on your Mac: there is no account, no server and no fee.

SecondNote began as a paid web service (Next.js, Supabase, Stripe and Gemini). This version replaces
all of that with the AI built into macOS.

## What it does

- Records the sound your Mac plays, plus a microphone if you like, or opens an audio or video file
- Writes the transcript and works out who said what
- Writes a summary, decisions and action items that you can edit
- Plays the recording from any line, decision or task, so you can check it
- Exports to Word or Markdown

## What it needs

- A Mac with an Apple chip and macOS 26 or later
- Apple Intelligence turned on, for the notes. Without it you still get the transcript.
- Meetings in English

## How it works

| Step | Done by |
|---|---|
| Recording | A Core Audio tap for the Mac's sound, so the app never needs to see the screen |
| Transcript | `SpeechAnalyzer`, built into macOS |
| Speakers | [Nemotron 3 Diarization](https://huggingface.co/nvidia/Nemotron-3-Diarization), run by [NeMo-Speech.cpp](https://github.com/NVIDIA/NeMo-Speech.cpp). Both are inside the app. |
| Notes | The Foundation Models framework, the language model behind Apple Intelligence |

The two hard parts:

**Joining words with speakers.** The transcript and the speaker times come from different models and
disagree by a fraction of a second, so the first words of a sentence often land on the previous person.
[`Transcript.swift`](Sources/Core/Transcript.swift) keeps sentences whole unless somebody clearly takes over.

**A small model that makes things up.** Apple's model only holds about 4,000 tokens, so it reads the
meeting in parts. It also invents tasks. The app therefore asks for a quote with every decision and task,
looks the quote up in the transcript, and drops anything nobody said
([`NoteCheck.swift`](Sources/Core/NoteCheck.swift)). The notes are still a draft and can miss things.

## Build it

You need Xcode 26 or later.

```sh
swift test             # the tests
./scripts/make-app.sh  # builds SecondNote.app and prints where it is
```

The first build downloads the speaker model, about 115 MB.

## Where your meetings are

In `~/Library/Application Support/SecondNote/Meetings`, one folder per meeting. Deleting a meeting
moves its folder to the Trash.

## Licenses

SecondNote's own code is under the [MIT license](LICENSE). The app also contains:

- Nemotron 3 Diarization by NVIDIA: [OpenMDW 1.1](Resources/Nemotron-LICENSE.txt)
- NeMo-Speech.cpp by NVIDIA and the libraries it uses: see `speakers/share/licenses` inside the app
