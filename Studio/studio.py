"""BMO Studio for local voice conversion and reference-guided English speech."""
import tkinter as tk
from tkinter import ttk, filedialog, messagebox
from pathlib import Path
import sys, subprocess, threading, queue, datetime
ROOT=Path(__file__).resolve().parent
DEST=ROOT/'Renders'
STYLES={
    'Korean-accented English  ·  Storyteller':'story',
    'Korean-accented English  ·  Playful':'play',
    'Korean-accented English  ·  Excited':'robot',
    'Original  ·  US English':'original',
}
window=tk.Tk()
window.title('BMO  ·  Voice studio')
window.geometry('670x683')
window.minsize(630,655)
outer=ttk.Frame(window,padding=(24,17))
outer.pack(expand=True,fill='both')
ttk.Label(outer,text='BMO   /   Voice studio',font=('Helvetica Neue',24,'bold')).pack(anchor='w')
ttk.Label(outer,text='Local rendering     •     RVC v2     •     40 kHz WAV',font=('Helvetica Neue',12)).pack(anchor='w',pady=(3,12))
tabs=ttk.Notebook(outer)
tabs.pack(fill='x')
textpage=ttk.Frame(tabs,padding=11)
filepage=ttk.Frame(tabs,padding=11)
tabs.add(textpage,text='Type a line')
tabs.add(filepage,text='Convert a recording')
strip=ttk.Frame(textpage)
strip.pack(fill='x',pady=(0,9))
ttk.Label(strip,text='Delivery').pack(side='left',padx=(0,12))
style=ttk.Combobox(strip,values=list(STYLES),state='readonly',width=39)
style.current(0)
style.pack(side='left',expand=True,fill='x')
entry=tk.Text(textpage,height=5,font=('Helvetica Neue',16),wrap='word',padx=11,pady=9,undo=True,relief='flat',highlightthickness=1,highlightbackground='#809A98')
entry.pack(fill='both',expand=True)
initial='Hey! I made you a little song. Do you want to hear it? Okay, close your eyes!'
entry.insert('1.0',initial)
src=tk.StringVar()
pathshow=tk.StringVar(value='Choose a dry recording with one speaker.')
def choose(path):
    src.set(str(path))
    pathshow.set(Path(path).name)
def browse():
    f=filedialog.askopenfilename(title='Choose a recording')
    if f:choose(f)
toprow=ttk.Frame(filepage)
toprow.pack(pady=(3,5))
ttk.Button(toprow,text='Choose audio…',command=browse).pack(side='left',padx=5)
trans=ttk.Button(toprow,text='Transcribe & edit',command=lambda:transcribe())
trans.pack(side='left',padx=5)
ttk.Label(filepage,textvariable=pathshow,wraplength=516).pack(pady=(0,10))
ttk.Label(filepage,text='Render WAV keeps your pronunciation and timing. To change the accent, use Transcribe & edit. Review the words, choose a delivery, then render a new reading.',wraplength=510,justify='left').pack(anchor='center')
if len(sys.argv)>1 and Path(sys.argv[1]).is_file():
    choose(Path(sys.argv[1]).resolve());tabs.select(filepage)
controls=ttk.Frame(outer)
controls.pack(fill='x',pady=(13,4))
controls.columnconfigure(1,weight=1)
def slider(i,name,low,high,default,fmt):
    v=tk.DoubleVar(value=default)
    ttk.Label(controls,text=name,width=16).grid(row=i,column=0,sticky='w',pady=6)
    tag=ttk.Label(controls,text=fmt(default),width=9,anchor='e')
    tag.grid(row=i,column=2,sticky='e')
    v.trace_add('write',lambda *_:tag.config(text=fmt(v.get())))
    ttk.Scale(controls,from_=low,to=high,variable=v).grid(row=i,column=1,sticky='ew',padx=6)
    return v
pitch=slider(0,'Pitch adjustment',-7,7,0,lambda v:f'{v:+.1f} st')
blend=slider(1,'Retrieval mix',0,1,.56,lambda v:f'{v:.0%}')
express=slider(2,'Pitch variation',.75,1.6,1.03,lambda v:f'{v:.2f}×')
prev_default=1.03
def delivery_change(*_):
    global prev_default
    val=1.20 if tabs.index('current')==1 or STYLES[style.get()]=='original' else 1.03
    if abs(express.get()-prev_default)<.001:express.set(val)
    prev_default=val
style.bind('<<ComboboxSelected>>',delivery_change)
tabs.bind('<<NotebookTabChanged>>',delivery_change)
delivery_change()
preserve=tk.BooleanVar(value=False)
ttk.Checkbutton(outer,text='Keep the input pitch center',variable=preserve).pack(anchor='w',pady=(3,9))
buttons=ttk.Frame(outer);buttons.pack(fill='x',pady=6)
buttons.columnconfigure(0,weight=1)
status=tk.StringVar(value='Ready. Your WAVs will appear in the Renders folder.')
latest=None
results=queue.Queue()
def play():
    if latest:subprocess.Popen(['/usr/bin/afplay',str(latest)])
def show():
    DEST.mkdir(exist_ok=True)
    subprocess.Popen(['/usr/bin/open',str(DEST)])
def process(cmd,out):
    try:
        run=subprocess.run(cmd,capture_output=True,text=True)
        if run.returncode or (out and not out.exists()):
            results.put((out,'',run.stderr or 'No output'))
        else:
            results.put((out,run.stdout.strip(),''))
    except Exception as error:results.put((out,'',str(error)))
def check():
    global latest
    if results.empty():
        window.after(160,check)
        return
    out,content,error=results.get()
    render.configure(state='normal')
    trans.configure(state='normal')
    entry.configure(state='normal')
    progress.stop()
    if error:
        status.set('Could not complete this take.')
        messagebox.showerror('BMO Studio',error.strip().splitlines()[-1][-510:])
        return
    if out is None:
        entry.edit_separator()
        entry.delete('1.0','end')
        entry.insert('1.0',content)
        entry.edit_separator()
        if STYLES[style.get()]=='original':style.current(0)
        tabs.select(textpage)
        delivery_change()
        entry.focus_set()
        status.set('Review the transcript, choose a delivery and click Render WAV.')
        return
    latest=out
    listen.configure(state='normal')
    status.set('Saved   '+out.name)
def launch(cmd,out,note):
    render.configure(state='disabled')
    trans.configure(state='disabled')
    entry.configure(state='disabled')
    status.set(note)
    progress.start(14)
    threading.Thread(target=process,args=(cmd,out),daemon=True).start()
    window.after(180,check)
def transcribe():
    if not src.get():
        browse()
        if not src.get():return
    if entry.get('1.0','end').strip() not in ('',initial):
        if not messagebox.askokcancel('Transcribe & edit','Replace your typed line with the transcript? You can undo this edit.'):
            return
    launch([sys.executable,str(ROOT/'transcribe.py'),src.get()],None,'Transcribing English locally…')
def start():
    typed=tabs.index('current')==0
    arg=entry.get('1.0','end').strip() if typed else src.get()
    if not arg:
        status.set('Type a line or choose a recording first.')
        return
    DEST.mkdir(exist_ok=True)
    now=datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    mode=STYLES[style.get()] if typed else 'converted'
    out=DEST/(mode.capitalize()+'-'+now+'.wav')
    cmd=[sys.executable,str(ROOT/'voice.py'),'--out',str(out),'--target','0' if preserve.get() else '260',
         '--shift',str(pitch.get()),'--express',str(express.get()),'--blend',str(blend.get())]
    if typed:cmd+=['--text='+arg,'--style',mode]
    else:cmd+=['--input',arg]
    launch(cmd,out,'Rendering locally… Longer takes need more time.')
render=ttk.Button(buttons,text='Render WAV',command=start)
render.grid(row=0,column=0,sticky='ew')
listen=ttk.Button(buttons,text='Play',command=play,state='disabled')
listen.grid(row=0,column=1,padx=8)
ttk.Button(buttons,text='Show renders',command=show).grid(row=0,column=2)
progress=ttk.Progressbar(outer,mode='indeterminate')
progress.pack(fill='x',pady=(8,5))
ttk.Label(outer,textvariable=status,wraplength=555).pack(anchor='w')
window.bind('<Command-Return>',lambda _:start() if render.instate(['!disabled']) else None)
if '--check-window' in sys.argv:
    window.update_idletasks()
    print('Panel height',outer.winfo_reqheight(),'window height',window.winfo_height())
    window.after(350,window.destroy)
window.mainloop()
