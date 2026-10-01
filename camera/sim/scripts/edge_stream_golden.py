"""Integer golden vectors for the streaming edge RTL (numpy only).

Run in an empty simulation directory. The reference evaluates whole images,
independent of the RTL line-buffer implementation, then supplies real raster
blanking and alternating Sobel/Scharr frames to the Verilog scoreboard.
"""
from pathlib import Path
import argparse
import itertools
import numpy as np

W, H, HT, VT, NF = 64, 48, 80, 64, 6

def correlate(a, k):
    r = len(k) // 2
    p = np.pad(a.astype(np.int64), r)
    out = np.zeros(a.shape, np.int64)
    for y in range(len(k)):
        for x in range(len(k)):
            out += int(k[y][x]) * p[y:y+a.shape[0], x:x+a.shape[1]]
    return out

def shifted(a, dy, dx):
    p = np.pad(a, 1)
    return p[1+dy:1+dy+a.shape[0], 1+dx:1+dx+a.shape[1]]

def grow(candidate, seed):
    near = np.zeros(candidate.shape, bool)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            near |= shifted(seed, dy, dx)
    return seed | (candidate & near)

def edges(gray, scharr):
    v = np.array([1, 4, 6, 4, 1], np.int64)
    gaussian = ((correlate(gray, np.outer(v, v)) + 128) >> 8) if scharr else gray
    a, b = (3, 10) if scharr else (1, 2)
    gx = correlate(gaussian, [[-a,0,a],[-b,0,b],[-a,0,a]])
    gy = correlate(gaussian, [[-a,-b,-a],[0,0,0],[a,b,a]])
    ax, ay = np.abs(gx), np.abs(gy)
    mag = ax+ay
    direction = np.where(ay*256 <= ax*106, 0,
                np.where(ay*256 >= ax*618, 2,
                np.where((gx<0)==(gy<0), 1, 3)))
    keep = np.zeros(gray.shape, bool)
    neighbors = [(0,-1,0,1),(-1,-1,1,1),(-1,0,1,0),(-1,1,1,-1)]
    for d, (y0,x0,y1,x1) in enumerate(neighbors):
        keep |= (direction==d) & (mag>shifted(mag,y0,x0)) & (mag>=shifted(mag,y1,x1))
    norm = mag >> (4 if scharr else 2)
    candidate, strong = keep & (norm>=8), keep & (norm>=16)
    linked = grow(candidate, grow(candidate, strong))
    strength = np.minimum(norm,255).astype(np.uint8)
    interior = np.zeros(gray.shape,bool)
    interior[6:-6,6:-6] = True
    return np.where(interior,strength,0), linked & interior

def frames():
    yy,xx=np.indices((H,W))
    rng=np.random.default_rng(81427)
    image=np.full((H,W),18,np.int64)
    image[9:34,10:27]=220
    image[(xx-45)**2+(yy-26)**2<90]=75
    image[(xx>31)&(yy>6)&(yy<xx-22)]=145
    noisy=np.clip(image+rng.integers(-7,8,(H,W)),0,255)
    diagonal=np.where(xx+yy>52,255,0).astype(np.int64)
    faint=np.where(xx>30,45,12).astype(np.int64)
    yield noisy,False
    yield noisy,True
    yield diagonal,False
    yield diagonal,True
    yield faint,True
    yield np.zeros((H,W),np.int64),False

def main():
    global W,H,HT,VT,NF
    parser=argparse.ArgumentParser()
    parser.add_argument('--full',action='store_true',help='1024x600, 1344x635, two algorithm frames')
    args=parser.parse_args()
    if args.full: W,H,HT,VT,NF=1024,600,1344,635,2
    stimulus=[]; expected=[]; count=0
    for gray,scharr in itertools.islice(frames(),NF):
        mag,edge=edges(gray,scharr)
        count+=int(edge.sum())
        for y in range(VT):
            for x in range(HT):
                de=x<W and y<H
                px,py=(x,y) if de else (0,0)
                g=int(gray[y,x]) if de else 203  # nonzero blanking must be ignored
                stimulus.append((int(de)<<31)|(int(scharr)<<30)|(px<<19)|(py<<8)|g)
                expected.append((int(mag[y,x])<<1)|int(edge[y,x]) if de else 0)
    Path('edge_stim.hex').write_text(''.join(f'{v:08x}\n' for v in stimulus))
    Path('edge_gold.hex').write_text(''.join(f'{v:03x}\n' for v in expected))
    # Direct linking test: distance 1/2 survive, distance 3 does not;
    # diagonal chains count, and an unseeded candidate island disappears.
    candidate=np.zeros((H,W),bool); seed=candidate.copy()
    seed[20,20]=True; candidate[20,20:26]=True
    candidate[21,21]=True; candidate[22,22]=True; candidate[23,23]=True
    candidate[30,35:41]=True
    gold=grow(candidate,grow(candidate,seed))
    assert gold[20,21] and gold[20,22] and not gold[20,23]
    assert gold[22,22] and not gold[23,23] and not gold[30,37]
    l_stim=[];l_gold=[]
    for y in range(VT):
        for x in range(HT):
            valid=x<W and y<H
            l_stim.append((int(candidate[y,x])<<1)|int(seed[y,x]) if valid else 0)
            l_gold.append(int(gold[y,x]) if valid else 0)
    Path('link_stim.hex').write_text(''.join(f'{v:x}\n' for v in l_stim))
    Path('link_gold.hex').write_text(''.join(f'{v:x}\n' for v in l_gold))
    print(f'Generated {len(stimulus)} raster clocks, {NF*W*H} active pixels, {count} contour pixels')

if __name__=='__main__': main()
