"""Write BMO_v2.index for other RVC v2 hosts. Studio itself reads emb.npy directly.

Run from this folder:
    uv run --python 3.11 --with faiss-cpu --with numpy export_index.py
"""
from pathlib import Path

import faiss
import numpy as np

ROOT = Path(__file__).resolve().parent
CELLS = 256


def main():
    vectors = np.ascontiguousarray(np.load(ROOT / 'emb.npy').astype('float32'))
    index = faiss.index_factory(vectors.shape[1], f'IVF{CELLS},Flat')
    index.train(vectors)
    index.add(vectors)
    index.nprobe = 8
    out = ROOT / 'BMO_v2.index'
    faiss.write_index(index, str(out))
    print(f'{out.name}: {index.ntotal} vectors')


if __name__ == '__main__':
    main()
