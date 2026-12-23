"""Offline English delivery from transcribed synthetic references on Apple silicon."""
import argparse
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
MODELS = ROOT / 'models'
REFS = MODELS / 'delivery'
os.environ.update(HF_HUB_OFFLINE='1', TRANSFORMERS_OFFLINE='1',
                  HF_HUB_DISABLE_TELEMETRY='1',TOKENIZERS_PARALLELISM='false')

def passages(text, limit=225):
    # Split on natural boundaries and bound GPU use for long scripts.
    for para in text.splitlines():
        words = para.strip().split()
        while words:
            if len(words[0]) > limit:
                raise ValueError('Please split very long words or links into shorter pieces.')
            n = 0
            length = 0
            while n < len(words) and length + len(words[n]) <= limit:
                length += 1 + len(words[n])
                n += 1
            if n < len(words):
                small = [i+1 for i,x in enumerate(words[:n]) if x.endswith(('.', '?', '!'))]
                if small and small[-1] >= max(1, n//4):
                    n = small[-1]
                else:
                    small = [i+1 for i,x in enumerate(words[:n]) if x.endswith((',', '—'))]
                    if small and small[-1] > n//2:
                        n = small[-1]
            yield ' '.join(words[:n])
            words = words[n:]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--out',required=True,type=Path)
    parser.add_argument('--style',choices=('story','play','robot'),default='story')
    parser.add_argument('--seed',type=int,default=41)
    args = parser.parse_args()
    lines = list(passages(sys.stdin.read()))
    if not lines:
        raise ValueError('Enter some English text first.')
    import mlx.core as mx
    import numpy as np
    import soundfile as sf
    from mlx_audio.tts.utils import load_model
    ref = json.loads((REFS / 'profiles.json').read_text())[args.style]
    wav, sr = sf.read(REFS / (args.style+'.wav'),dtype='float32')
    model = load_model(str(MODELS / 'qwen'))
    if model.sample_rate != sr or model.tokenizer is None or not model.speech_tokenizer.has_encoder:
        raise RuntimeError('Unable to initialize the local reference speech model.')
    context = mx.array(wav)
    out = []
    for i, line in enumerate(lines):
        # Keep English numbers and abbreviations in English if they are not spelled out.
        lang = 'english' if re.search(r'\d|\b[A-Z]{2,}\b',line) else 'korean'
        cap = min(850,max(95,round(len(line)*2.2+40)))
        for trial in range(2):
            mx.random.seed((args.seed + i*71 + trial*17) & 0xffffffff)
            seg = next(model.generate(text=line,lang_code=lang,ref_audio=context,
                         ref_text=ref['transcript'],max_tokens=cap,temperature=.73,
                         top_k=35,top_p=.92))
            y = np.array(seg.audio,dtype=np.float32).reshape(-1)
            if (.20*sr < len(y) < (cap-1)*sr/12.5 and np.isfinite(y).all() and
                    np.max(np.abs(y)) > .005):
                break
        else:
            raise RuntimeError('The reading was incomplete. Split this sentence into shorter phrases and try again.')
        if out:
            out.append(np.zeros(int(.22*sr),dtype=np.float32))
        out.append(y)
    sf.write(args.out,np.concatenate(out),sr,subtype='FLOAT')

if __name__=='__main__':
    main()
