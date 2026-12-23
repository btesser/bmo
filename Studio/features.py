from pathlib import Path
import numpy as np
import torch,torchaudio as ta,onnxruntime as ort,soundfile as sf,soxr
from scipy.signal import butter,sosfiltfilt
from functools import lru_cache
from librosa.filters import mel
from torch.nn import functional as F
base=Path(__file__).resolve().parent/'models'/'rvc'
torch.set_num_threads(3)
@lru_cache(maxsize=1)
def encoder():
    m=ta.models.hubert_base()
    d=torch.load(base/'pytorch_model.bin',map_location='cpu',weights_only=True)
    m.load_state_dict({k:d[k.replace('encoder.transformer.','encoder.').replace('encoder.feature_projection.','feature_projection.')] for k in m.state_dict()})
    return m.eval().requires_grad_(False)
@lru_cache(maxsize=1)
def estimator():
    o=ort.SessionOptions()
    o.intra_op_num_threads=3
    o.inter_op_num_threads=1
    return ort.InferenceSession(str(base/'rmvpe.onnx'),sess_options=o,providers=['CPUExecutionProvider'])
@lru_cache(maxsize=1)
def fb():
    return torch.from_numpy(mel(sr=16000,n_fft=1024,n_mels=128,fmin=30,fmax=8000,htk=True))
def getpitch(x):
    mag=torch.stft(x,1024,160,window=torch.hann_window(1024),return_complex=True).abs()
    spec=torch.log((fb()@mag).clamp(min=1e-5))
    n=spec.size(-1)
    im=F.pad(spec,(0,(-n)%32))[None].numpy()
    y=estimator().run(None,{'input':im})[0][0,:n]
    centers=y.argmax(axis=1)
    j=np.arange(360)[None,:]
    y0=y*(np.abs(j-centers[:,None])<=4)
    c=(y0*(20*j+1997.3794084376191)).sum(1)/np.maximum(y0.sum(1),1e-8)
    return np.where(y.max(1)>.03,10*2**(c/1200),0).astype('float32')
def pitchbins(f):
    b=1+254*(np.log1p(f/700)-np.log1p(50/700))/(np.log1p(1100/700)-np.log1p(50/700))
    return b.round().clip(1,255).astype('int64')
@torch.inference_mode()
def extract(x):
    xx=torch.from_numpy(x.astype('float32'))
    h=encoder().extract_features(xx[None],num_layers=12)[0][-1][0].numpy()
    f=getpitch(xx)[:len(h)*2]
    return h,f
def hp(x,sr):
    x=sosfiltfilt(butter(5,55,fs=sr,btype='highpass',output='sos'),x).astype('float32')
    return x*(.75/max(.02,abs(x).max())+.08)
def synth(text,voice='af_heart',speed=1):
    from kokoro_onnx import Kokoro
    p=base.parent/'tts'
    k=Kokoro(str(p/'kokoro-v1.0.onnx'),str(p/'voices-v1.0.bin'))
    return k.create(text,voice=voice,speed=speed,lang='en-us')
if __name__=='__main__':
    import time
    t=time.time()
    x,r=synth('Hey, I made a tiny song for you. Want to hear it?')
    sf.write('test.wav',x,r)
    print(r,len(x),time.time()-t)
    for a in range(3):
        t=time.time()
        h,f=extract(soxr.resample(x,r,16000))
        print(h.shape,np.mean(h**2),f.shape,np.median(f[f>0]),time.time()-t)
