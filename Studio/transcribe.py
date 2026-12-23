"""Transcribe speech to editable English words without sending audio off the Mac."""
import sys,os
from pathlib import Path
os.environ['HF_HUB_OFFLINE']='1'
from faster_whisper import WhisperModel
from faster_whisper.audio import decode_audio
import numpy as np

def main(path):
    model_dir=Path(__file__).resolve().parent/'models'/'recognition'
    signal=decode_audio(str(path),sampling_rate=16000)
    if not len(signal) or np.max(np.abs(signal))<.0005:
        raise ValueError('The recording is silent. Please choose a spoken take.')
    model=WhisperModel(str(model_dir),device='cpu',compute_type='float32',
                       cpu_threads=6,local_files_only=True)
    seg,_=model.transcribe(signal,language='en',condition_on_previous_text=False,
                           beam_size=4,vad_filter=True,
                           vad_parameters=dict(threshold=.29,min_silence_duration_ms=600))
    text=' '.join(x.text.strip() for x in seg if x.text.strip())
    if not text:
        raise ValueError('No words detected. Please choose a recording with clear speech.')
    print(text)
if __name__=='__main__':
    main(Path(sys.argv[1]).resolve(strict=True))
