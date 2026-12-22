#!/bin/bash
# Install a private copy so the app can run independently of the training job.
set -euo pipefail
source_dir="${1:?Pass your local Studio project directory}"
voice="$source_dir/outputs/Voice model"
asr="$voice/models/recognition"
weights="${2:-$voice/BMO_v2.pth}"
target="$HOME/Library/Application Support/BMO Face"
for file in "$voice/voice.py" "$weights" "$asr/model.bin" "$voice/emb.npy" \
    "$voice/delivery.py" "$voice/delivery-requirements.txt" \
    "$voice/models/qwen/model.safetensors" "$voice/models/qwen/speech_tokenizer/model.safetensors" \
    "$voice/models/delivery/profiles.json" "$voice/models/delivery/story.wav"; do
    if [[ ! -s "$file" ]]; then echo "Missing $file" >&2; exit 1; fi
done
mkdir -p "$target"
if [[ ! -x "$target/venv/bin/python" ]]; then
    uv venv --python 3.11 "$target/venv"
fi
# Share the RVC environment's NumPy version so the worker can keep MLX in memory.
uv pip install --python "$target/venv/bin/python" -r "$voice/requirements.txt" \
    -r <(grep -v '^numpy==' "$voice/delivery-requirements.txt") silero-vad==6.3
mkdir -p "$target/voice/models" "$target/asr"
cp -R "$voice/"{infer,LICENSE,features.py,voice.py,delivery.py,emb.npy} "$target/voice/"
cp -R "$voice/models/"{rvc,tts,delivery,qwen} "$target/voice/models/"
cp -R "$asr/" "$target/asr/"
cp "$weights" "$target/voice/BMO_v2.pth"
echo "Installed Qwen3-TTS Storyteller and $weights in $target"
