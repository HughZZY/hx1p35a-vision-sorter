"""Approximate pre-LIFT RGB from user's three-blue HDMI MJPEG frame.
LIFT3 highlights are lossy; this replay complements hardware validation.
"""
from pathlib import Path
from PIL import Image
import numpy as np
import cv2
import argparse
parser=argparse.ArgumentParser()
parser.add_argument('--green',action='store_true')
args=parser.parse_args()
root=Path(__file__).resolve().parents[2]
p=root/'sim/color_regression'
name='green_feedback' if args.green else 'three_blue'
a=np.array(Image.open(root/f'build/integrated_20261007_134705_762_e4780c/board/{name}.png').convert('RGB'))[60:660,128:1152].copy()
a[:76]=a[80:81]
a[548:588,:190]=a[548:588,194:195]
# Reconstruct overlay stripes from local neighbours. Copying a single row
# makes artificial shoulders on a diagonal triangle edge and invalidates it.
mask=np.zeros((600,1024),np.uint8);mask[:,815:824]=255
a=cv2.inpaint(a,mask,4,cv2.INPAINT_NS)
# The horizontal cyan line intersects silhouettes. Interpolate corresponding
# foreground run boundaries as well as RGB, so it cannot create a new shoulder.
# This remains an approximate restoration, never sensor-raw evidence.
def anchors(row):
    v=row.astype(int)
    fg=(v[:,1]>v[:,0]+8)&(v.max(1)-v.min(1)>18)
    fg=cv2.morphologyEx(fg.astype(np.uint8)[None,:],cv2.MORPH_CLOSE,np.ones((1,11),np.uint8))[0]!=0
    edges=np.r_[0,np.where(fg[1:]!=fg[:-1])[0]+1,1024]
    spans=[(l,h-1) for l,h in zip(edges[:-1],edges[1:]) if fg[l] and h-l>=20]
    spans=sorted(sorted(spans,key=lambda p:p[1]-p[0],reverse=True)[:3])
    return np.array([0]+[x for span in spans for x in span]+[1023],dtype=float)
upper,lower=288,312
au,al=anchors(a[upper]),anchors(a[lower])
if len(au)!=len(al) or len(au)<4:
    raise RuntimeError('Overlay reconstruction cannot match foreground runs')
for y in range(upper+1,lower):
    t=(y-upper)/(lower-upper);middle=au*(1-t)+al*t
    xu=np.interp(np.arange(1024),middle,au);xl=np.interp(np.arange(1024),middle,al)
    for c in range(3):
        a[y,:,c]=np.interp(xu,np.arange(1024),a[upper,:,c])*(1-t)+np.interp(xl,np.arange(1024),a[lower,:,c])*t
a=(a.astype(np.uint16)//3).astype(np.uint8)
Image.fromarray(a).save(p/f'{name}_replay_input.png')
(p/'capture_replay.hex').write_text('\n'.join(bytes(v).hex() for v in a.reshape(-1,3)))
