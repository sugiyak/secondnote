#!/bin/sh
# Downloads the speaker model and the program that runs it (about 115 MB) into the build folder.
# The versions are fixed and the checksums are compared, so everybody builds the same app.
set -e
work="${WORK:-$HOME/Library/Caches/SecondNote-build}"

engine=https://github.com/NVIDIA/NeMo-Speech.cpp/releases/download/v0.3.1/nemo-speech-0.3.1-macos-aarch64-metal.tar.gz
engine_sum=97f776f7dfb2c17c591105b1fab5125908ce7ac235d8d34fe0193e47595df326
model=https://huggingface.co/nvidia/Nemotron-3-Diarization/resolve/52a432672732425e4c19765b9fec9b5810e6f4ba/Nemotron-3-Diarization.q8_0.gguf
model_sum=08456d9e22cd9a323c0364d98375f3746d6e68507ebb705cd46438c534c7a3a1

get() { # address, file, checksum
  if ! echo "$3  $2" | shasum -a 256 --check --status 2>/dev/null; then
    echo "Downloading $(basename "$2")…"
    curl --fail --location --progress-bar --output "$2" "$1"
    echo "$3  $2" | shasum -a 256 --check --status || { echo "$2 doesn't match its checksum." >&2; exit 1; }
  fi
}

mkdir -p "$work/speakers"
get "$engine" "$work/nemo-speech.tar.gz" "$engine_sum"
get "$model" "$work/speakers/Nemotron-3-Diarization.q8_0.gguf" "$model_sum"
tar -xzf "$work/nemo-speech.tar.gz" -C "$work/speakers" --strip-components 1 '*/bin' '*/lib' '*/share/licenses'
