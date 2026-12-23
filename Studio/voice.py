"""Local BMO voice conversion and speech synthesis."""
import sys,os
from pathlib import Path
from functools import lru_cache
import argparse,subprocess,re
import numpy as np,soundfile as sf,torch,soxr
from scipy.ndimage import uniform_filter1d,maximum_filter1d

from features import extract,synth,hp,pitchbins
from infer.module.models import SynthesizerTrnMs768NSFsid
base=Path(__file__).resolve().parent
pth=base/'BMO_v2.pth'
index=base/'emb.npy'

torch.set_num_threads(5)
@lru_cache(maxsize=1)
def loadmodel(path):
    d=torch.load(path,weights_only=True,map_location='cpu')
    net=SynthesizerTrnMs768NSFsid(*d['config'],is_half=False)
    del net.enc_q
    net.load_state_dict(d['weight'],strict=True)
    net.eval().requires_grad_(False)
    net.remove_weight_norm()
    return net
@lru_cache(maxsize=1)
def loadindex():
    return torch.from_numpy(np.load(index))
def search(h):
    vec=loadindex()
    chunks=[]
    for x in torch.from_numpy(h).split(128):
        d=torch.cdist(x,vec)
        distances,ids=d.topk(8,largest=False)
        w=distances.clamp(min=1.e-4).pow(-4)
        chunks.append((vec[ids]*(w/w.sum(1,keepdims=True))[:,:,None]).sum(axis=1))
    return torch.cat(chunks).numpy()
def read_input(f):
    try:
        a,r=sf.read(f,dtype='float32',always_2d=True)
        return a.mean(axis=1),r
    except Exception:
        y=subprocess.check_output(['ffmpeg','-v','error','-nostdin','-protocol_whitelist','file,pipe','-i',str(Path(f).resolve()),'-vn','-ar','40000','-ac','1','-f','f32le','-'])
        return np.frombuffer(y,np.float32),40000
@torch.inference_mode()
def convert(audio,sr,path=pth,blend=.47,target=253,shift=0,express=1.0):
    if audio.ndim==2:audio=audio.mean(axis=1)
    if len(audio)<.2*sr or not np.all(np.isfinite(audio)) or np.max(abs(audio))<.0001:raise ValueError("Please use a non-silent recording at least 0.2 seconds long.")
    x=hp(soxr.resample(audio.astype(np.float32),sr,16000),16000)
    pad=8000
    # Split long recordings near quiet spots, retaining real context at each cut.
    edges=[0];level=uniform_filter1d(abs(x),1400)
    while len(x)-edges[-1]>23*16000:
        left=edges[-1]+16*16000
        z=left+np.argmin(level[left:left+96000])
        edges.append(z//320*320)
    edges.append(len(x))
    line=np.pad(x,(pad,pad+640),mode='reflect')
    parts=[]
    for a,b in zip(edges,edges[1:]):
        h,f=extract(line[a:b+2*pad+640])
        parts.append((h,f))
    allf=np.concatenate([f[50:-50] for _,f in parts])
    voice=allf[(allf>55)&(allf<670)]
    if not len(voice):raise ValueError('No voiced speech detected.')
    med=np.median(voice)
    mult=2**(shift/12)
    if target>0:mult*=target/med
    net=loadmodel(path)
    results=[]
    for j,(h,f) in enumerate(parts):
        mapped=np.where(f>0,np.clip(med*mult*(np.maximum(f,1)/med)**express,58,810),0).astype(np.float32)
        if blend:
            z=search(h)
            mix=blend*np.where(f[::2,None]>0,1,.48).astype('float32')
            h=h*(1-mix)+z*mix
        H=torch.from_numpy(np.repeat(h,2,axis=0)).float()[None]
        pitch=torch.from_numpy(pitchbins(mapped))[None]
        y=net.infer(H,torch.LongTensor([len(f)]),pitch,torch.from_numpy(mapped)[None],torch.LongTensor([0]))[0][0,0].numpy()
        n=round(edges[j+1]*2.5)-round(edges[j]*2.5)
        results.append(y[20000:20000+n])
    y=np.concatenate(results)
    # Reduce hiss in real pauses, leaving breaths and consonants intact.
    env=uniform_filter1d(maximum_filter1d(abs(x),1600),640)
    gate=np.clip(env/.019,.018,1)
    y*=np.interp(np.arange(len(y))*.4,np.arange(len(gate)),gate)
    if not np.all(np.isfinite(y)) or abs(y).max()<.001:raise ValueError('Voice rendering failed')
    for a in [y,y[::-1]]:a[:240]*=np.linspace(0,1,240)
    return .93*y/max(.025,np.max(abs(y)))
def read_line(text,style,seed,voice,speed):
    from tempfile import TemporaryDirectory
    text=re.sub(r'(?i)\bBMO\b','Beemo',text)
    if style=='original':
        return synth(text,voice,speed)
    runner=base/'.delivery/bin/python'
    if not runner.is_file():
        raise RuntimeError('This speech style needs the MLX environment. Run Studio/setup.sh or select Original.')
    with TemporaryDirectory(prefix='bmo-delivery-') as folder:
        out=Path(folder)/'line.wav'
        result=subprocess.run([str(runner),str(base/'delivery.py'),'--style',style,
            '--seed',str(seed),'--out',str(out)],input=text,text=True,capture_output=True)
        if result.returncode!=0 or not out.is_file():
            reason=(result.stderr or result.stdout).strip().splitlines()
            raise RuntimeError('Speech generation failed. '+(reason[-1] if reason else 'Check Apple GPU access.'))
        x,sr=read_input(out)
    if speed!=1:
        import librosa
        x=librosa.effects.time_stretch(x,rate=speed)
    return x,sr

def run():
    p=argparse.ArgumentParser(description='Local BMO voice. Use either --text or --input.')
    g=p.add_mutually_exclusive_group(required=True)
    g.add_argument('--text')
    g.add_argument('--input',type=Path)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--model',type=Path,default=pth)
    p.add_argument('--shift',type=float,default=0)
    p.add_argument('--target',type=float,default=260,help='Median Hz, or 0 to retain input pitch')
    p.add_argument('--blend',type=float,default=.56)
    p.add_argument('--express',type=float,default=None)
    p.add_argument('--style',choices=['story','play','robot','original'],default=None,
                   help='English reading style. Original uses Kokoro. Other styles use bundled synthetic references.')
    p.add_argument('--seed',type=int,default=41)
    p.add_argument('--voice',default=None,help='Kokoro preset. Implies --style original')
    p.add_argument('--speed',type=float,default=1.0)
    args=p.parse_args()
    if args.out.exists():p.error('Choose a new WAV filename')
    if not .5<=args.speed<=2 or not 0<=args.blend<=1:p.error('Speed range is 0.5–2 and blend range is 0–1')
    if args.input and (args.style or args.voice):p.error('Style controls apply to typed lines. Use Transcribe & edit to reread a recording.')
    if args.voice and args.style not in (None,'original'):p.error('Kokoro voices are available with --style original')
    if args.text is not None and not args.text.strip():p.error('Type a line first.')
    style=args.style or ('original' if args.voice else 'story')
    if args.text is not None:
        x,r=read_line(args.text,style,args.seed,args.voice or 'af_sky',args.speed)
    else:
        x,r=read_input(args.input)
    express=args.express if args.express is not None else (1.2 if args.input or style=='original' else 1.03)
    torch.manual_seed(401)
    y=convert(x,r,args.model,args.blend,args.target,args.shift,express)
    with args.out.open('xb') as file:
        sf.write(file,y,40000,format='WAV',subtype='PCM_24')
    print(args.out)

if __name__=='__main__':run()
