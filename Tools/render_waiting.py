"""Run with the Agents BMO Python environment, then rebuild the app."""
from pathlib import Path
import sys

import numpy as np
import soundfile as sf

RESOURCES = Path(__file__).resolve().parents[1] / 'Resources'
sys.path.insert(0, str(RESOURCES))
from assistant import Models

LINES = {
    'let-me-think': 'Hmm. Let me think.',
    'one-little-second': 'One little second.',
    'gears': 'My gears are turning.',
    'good-question': 'Ooh, good question!',
    'let-me-see': 'Let me see here.',
    'think-bmo': 'Think, BMO, think!',
    'pieces': "I'm putting the pieces together.",
    'just-a-moment': 'Just a moment, please.',
    'buttons': 'My buttons are buzzing.',
    'thinking': "Okay, I'm thinking.",
    'boop': 'Boop! Still thinking.',
    'teeny-tiny': 'Give me a teeny tiny second.',
    'figure-it-out': 'Oh, let me figure that out.',
    'hang-on': 'Hang on, my friend.',
    'really-hard': 'Let me think really hard.',
}


def save(name, audio):
    # Leave room for quiet consonants and a short breath before the reply.
    active = np.flatnonzero(np.abs(audio) > .012)
    x = audio[max(0, active[0]-2400):active[-1]+5000].copy()
    x *= min(.94 / np.max(np.abs(x)), .14 / np.sqrt(np.mean(x*x)))
    fade = np.linspace(0, 1, 160)
    x[:160] *= fade
    x[-160:] *= fade[::-1]
    path = RESOURCES / 'Waiting' / (name + '.wav')
    path.parent.mkdir(exist_ok=True)
    sf.write(path, np.pad(x, (0, 4800)), 40000, subtype='PCM_24')


if __name__ == '__main__':
    models = Models(Path.home() / 'Library/Application Support/BMO Face', interactive=False)
    for name, text in LINES.items():
        save(name, models.render(text))
