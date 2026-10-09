"""Approximate camera RGB from HDMI capture (lossy MJPEG and clipped lift).

This is a regression aid, not a replacement for raw camera/hardware validation.
Uses the displayed LIFT2 of the saved flashlight frame; removes overlay pixels.
"""
from pathlib import Path
import numpy as np
from PIL import Image
root=Path(__file__).resolve().parents[2]
a=np.array(Image.open(root/'sim/color_regression/flashlight_user.png').convert('RGB'))[60:660,128:1152].copy()
a[:76]=a[80:81]
a[548:588,:190]=a[548:588,194:195]
a[:,818:821]=a[:,815:816]
a[299:302]=a[296:297]
# Strip the coloured belt overlay without removing the physical boundary.
for y in range(100,520):
    mask=(a[y,:,0]>180)&(a[y,:,1]>70)&(a[y,:,1]<200)&(a[y,:,2]<100)
    a[y,mask]=a[max(0,y-2),mask]
a=(a.astype(np.uint16)//2)
# Match causal 2x2 streaming smoother (boundary replication).
b=np.pad(a,((1,0),(1,0),(0,0)),mode='edge')
a=((b[1:,1:]+b[1:,:-1]+b[:-1,1:]+b[:-1,:-1]+2)//4).astype(np.uint8)
Image.fromarray(a).save(root/'sim/color_regression/flashlight_replay_input.png')
(root/'sim/color_regression/capture_replay.hex').write_text('\n'.join(bytes(p).hex() for p in a.reshape(-1,3)))
