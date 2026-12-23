#!/bin/bash
# Create the Python environments and download the public base models (about 4.5 GB).
# The trained BMO voice is already in this folder. Safe to run again: verified files are kept.
set -euo pipefail
cd "$(dirname "$0")"

if [[ "$(uname -sm)" != "Darwin arm64" ]]; then
    echo "BMO Studio needs a Mac with Apple silicon." >&2; exit 1
fi
for tool in uv ffmpeg; do
    if ! command -v "$tool" >/dev/null; then
        echo "Missing $tool. Install it with: brew install $tool" >&2; exit 1
    fi
done

hf="https://huggingface.co"
qwen="$hf/mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit/resolve/e7dd0585652209fa0d7783659aad4e8a324de11c"
whisper="$hf/Systran/faster-whisper-small.en/resolve/d1d751a5f8271d482d14ca55d9e2deeebbae577f"
rvc="$hf/lj1995/VoiceConversionWebUI/resolve/e6d0c1a17da07c33557852f9dfa2bd44cc75737d"
kokoro="https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0"

verified() { [[ "$(shasum -a 256 "$1" | cut -d' ' -f1)" == "$2" ]]; }

# fetch <destination> <url> [sha256]
fetch() {
    local file="models/$1" url="$2" sum="${3:-}"
    if [[ -s "$file" ]] && { [[ -z "$sum" ]] || verified "$file" "$sum"; }; then return; fi
    echo "Downloading $1"
    mkdir -p "$(dirname "$file")"
    curl --fail --location --progress-bar --retry 3 --continue-at - --output "$file.part" "$url"
    if [[ -n "$sum" ]] && ! verified "$file.part" "$sum"; then
        rm -f "$file.part"
        echo "Checksum mismatch for $1. Run setup.sh again." >&2; exit 1
    fi
    mv "$file.part" "$file"
}

for name in config.json generation_config.json merges.txt model.safetensors.index.json \
    preprocessor_config.json tokenizer_config.json vocab.json speech_tokenizer/config.json \
    speech_tokenizer/configuration.json speech_tokenizer/preprocessor_config.json; do
    fetch "qwen/$name" "$qwen/$name"
done
fetch qwen/model.safetensors "$qwen/model.safetensors" \
    b965c581ccf6aa852a4124feeb7a8a111542ee7b213139368b4cc7ba7fd4728b
fetch qwen/speech_tokenizer/model.safetensors "$qwen/speech_tokenizer/model.safetensors" \
    836b7b357f5ea43e889936a3709af68dfe3751881acefe4ecf0dbd30ba571258

for name in config.json tokenizer.json vocabulary.txt; do
    fetch "recognition/$name" "$whisper/$name"
done
fetch recognition/model.bin "$whisper/model.bin" \
    62b2a45b05ee59acb4a5341b33ee35e041395d378d418a18acfe4c9e768ee37a

fetch rvc/pytorch_model.bin "$rvc/hubert_base/pytorch_model.bin" \
    cc8c20f4b90a520757260197a3ff2505705a7adbd20ad9eeaa4e1a9b38442ef5
fetch rvc/rmvpe.onnx "$rvc/rmvpe.onnx" \
    5370e71ac80af8b4b7c793d27efd51fd8bf962de3a7ede0766dac0befa3660fd
fetch tts/kokoro-v1.0.onnx "$kokoro/kokoro-v1.0.onnx" \
    7d5df8ecf7d4b1878015a32686053fd0eebe2bc377234608764cc0ef3636a6c5
fetch tts/voices-v1.0.bin "$kokoro/voices-v1.0.bin" \
    bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d

# MLX and RVC need different NumPy releases, so each has its own environment.
[[ -x .venv/bin/python ]] || uv venv --python 3.11 .venv
uv pip install --python .venv/bin/python -r requirements.txt
[[ -x .delivery/bin/python ]] || uv venv --python 3.11 .delivery
uv pip install --python .delivery/bin/python -r delivery-requirements.txt

echo "BMO Studio is ready. Open \"BMO Studio.command\" or run voice.py from this folder."
