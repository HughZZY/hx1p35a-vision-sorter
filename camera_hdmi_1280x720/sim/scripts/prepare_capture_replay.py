from pathlib import Path
from PIL import Image
import numpy as np
root=Path(__file__).resolve().parents[2]
im=Image.open(root/'sim/board_color_20261006/first_frame.png').convert('RGB').crop((80,50,720,550)).resize((1024,600),Image.Resampling.BILINEAR)
a=np.array(im)
# Remove old OSD, logo and count line; retain actual object/rail pixels.
a[:76]=a[80:81]
a[540:590,:160]=a[540:590,180:181]
a[:,814:826]=a[:,810:811]
Image.fromarray(a).save(root/'sim/color_regression/capture_replay_input.png')
(root/'sim/color_regression/capture_replay.hex').write_text('\n'.join(bytes(p).hex() for p in a.reshape(-1,3)))
