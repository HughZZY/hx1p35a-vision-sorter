"""Independent integer Otsu and intermeans fixtures for the hardware tests."""
from pathlib import Path
import random

OUT = Path(__file__).resolve().parent.parent / "data" / "threshold_validation"
OUT.mkdir(parents=True, exist_ok=True)
N=192
rng=random.Random(20261001)
cases=[
    [40 if i<N//2 else 200 for i in range(N)],
    [i for i in range(N)],
    [rng.randrange(256) for _ in range(N)],
    [10 if i<140 else 80 if i<176 else 220 for i in range(N)],
    [(i*73+17)%256 for i in range(N)],
    [77]*N,
    [],
    [0 if i%3 else 255 for i in range(N)],
]

def solve(values, previous):
    if not values:
        return previous
    hist=[values.count(i) for i in range(256)]
    total=len(values); full=sum(values); low_n=low_s=0
    best=None; threshold=previous[0]
    for t in range(255):
        low_n+=hist[t];low_s+=t*hist[t]
        if not 0<low_n<total:
            continue
        score=(full*low_n-total*low_s)**2//(low_n*(total-low_n))
        if best is None or score>best:
            best=score;threshold=t
    if best is None:
        return previous
    iterative=full//total
    for _ in range(16):
        lo=[x for x in values if x<=iterative]
        hi=[x for x in values if x>iterative]
        if not lo or not hi:
            iterative=previous[1]
            break
        updated=(sum(lo)//len(lo)+sum(hi)//len(hi))//2
        delta=abs(updated-iterative)
        iterative=updated
        if delta<=1:
            break
    return threshold,iterative

expected=[];prev=(96,96)
for values in cases:
    prev=solve(values,prev);expected.append(prev)
(OUT/"samples.hex").write_text("".join(f"{x:02x}\n" for v in cases for x in (v or [0]*N)),encoding="ascii")
(OUT/"expected.hex").write_text("".join(f"{a:02x}{b:02x}\n" for a,b in expected),encoding="ascii")
print("threshold integer golden:",expected)
