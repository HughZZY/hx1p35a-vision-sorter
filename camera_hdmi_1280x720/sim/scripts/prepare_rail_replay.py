"""Lossy HDMI LIFT1 replay from confirmed blue-rail false-positive recording.
Only known overlay rows/columns are removed. No physical rail is masked out.
Input already includes the previous ISP mean filter; cannot reconstruct raw.
"""
from pathlib import Path
from PIL import Image
import numpy as np
root=Path(__file__).resolve().parents[2]
p=root/'sim/color_regression'
a=np.array(Image.open(root/'build/integrated_20261006_204317_505_c558bd/board/sweep_13.png').convert('RGB'))[60:660,128:1152].copy()
a[:76]=a[80:81]
a[548:588,:190]=a[548:588,194:195]
# Remove four known box borders and labels without changing interiors.
for x0,y0,x1,y1 in [(89,188,342,368),(456,197,677,360),(734,225,959,402),(0,473,719,495)]:
    left=max(0,x0-6);right=min(1024,x1+7)
    a[max(0,y0-19):y0-2,left:right]=a[max(0,y0-23):max(0,y0-23)+1,left:right]
    for x in [x0,x1]:
        l=max(0,x-6);r=min(1024,x+7);ref=max(0,x0-10) if x==x0 else min(1023,x1+10)
        if x==0:ref=10
        a[max(0,y0-6):min(600,y1+7),l:r]=a[max(0,y0-6):min(600,y1+7),ref:ref+1]
    for y in [y0,y1]:
        ref=y0-10 if y==y0 else y1+10
        a[y-6:y+7,left:right]=a[ref:ref+1,left:right]
a[:,817:822]=a[:,813:814]
a[295:306]=a[291:292]
# Cyan centroid crosses in object interiors.
for x,y in [(216,276),(559,275),(846,313)]:
    a[y-5:y+6,x-5:x+6]=a[y-5:y+6,x+7:x+8]
Image.fromarray(a).save(p/'rail_replay_input.png')
(p/'capture_replay.hex').write_text('\n'.join(bytes(v).hex() for v in a.reshape(-1,3)))
