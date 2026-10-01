"""Read-only RGB threshold/RLE audit. No RTL simulation or shape validation."""
from pathlib import Path
import csv
import hashlib
import json
import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
SOURCE = Path('D:/FPGA/Project/Results/RealVideo')
RTL = Path('D:/FPGA/Project/camera/user_source/hdl_source/vision/vision_objects.v')
FILES = ['frame_390.png', 'frame_1680.png']
PALETTE = np.array([[0, 0, 0], [255, 70, 70], [60, 255, 90], [50, 140, 255]], dtype=np.uint8)
NAMES = ['background', 'red', 'green', 'blue']

def segment(rgb):
    # Signed promotion prevents uint8 addition wraparound; RTL uses 9-bit sums.
    r, g, b = np.asarray(rgb, dtype=np.int16).transpose(2, 0, 1)
    return np.select([(r > g+40) & (r > b+40),
                      (g > r+30) & (g > b+30),
                      (b > r+40) & (b > g+30)], [1, 2, 3], default=0).astype(np.uint8)

def audit(mask):
    parent = [0]
    runs, rows = [], []
    previous = []
    def root(n):
        while parent[n] != n:
            parent[n] = parent[parent[n]]
            n = parent[n]
        return n
    for y, row in enumerate(mask):
        boundaries = np.flatnonzero(np.r_[True, row[1:] != row[:-1], True])
        current = []
        for left, right in zip(boundaries[:-1], boundaries[1:]):
            color = int(row[left])
            if not color:
                continue
            left, right = int(left), int(right)-1
            neighbors = {root(label) for pl, pr, pc, label in previous
                         if pc == color and pl <= right+1 and pr+1 >= left}
            if neighbors:
                label = min(neighbors)
                for n in neighbors:
                    parent[n] = label
            else:
                label = len(parent)
                parent.append(label)
            current.append((left, right, color, label))
            runs.append((y, left, right, color, label))
        rows.append(len(current))
        previous = current
    components = {}
    for y, left, right, color, label in runs:
        label = root(label)
        if label not in components:
            components[label] = dict(color=NAMES[color], area=0, bbox=[left,y,right,y])
        item = components[label]
        item['area'] += right-left+1
        box = item['bbox']
        item['bbox'] = [min(box[0],left), min(box[1],y), max(box[2],right), max(box[3],y)]
    components = sorted(components.values(), key=lambda item: -item['area'])
    return dict(size=[mask.shape[1],mask.shape[0]],
                selected_pixels={NAMES[c]:int(np.count_nonzero(mask == c)) for c in (1,2,3)},
                total_runs=len(runs), max_runs_per_line=max(rows),
                rows_over_128=sum(n > 128 for n in rows),
                provisional_labels=len(parent)-1,
                component_count=len(components),
                components_area_ge_64=[c for c in components if c['area']>=64],
                components_area_ge_256=[c for c in components if c['area']>=256],
                largest_components=components[:12],
                capacity_exceeded=dict(total_runs=len(runs)>4096,
                                       runs_per_line=max(rows)>128,
                                       provisional_labels=len(parent)-1>255)), rows

output = dict(scope='Software reproduction of RGB segmentation and same-color 8-connected RLE only; not RTL simulation or shape/classification validation.',
              rtl_sha256=hashlib.sha256(RTL.read_bytes()).hexdigest(),
              thresholds='R>G+40 and R>B+40; else G>R+30 and G>B+30; else B>R+40 and B>G+30; strict inequalities, signed intermediate sums.',
              capacities=dict(MAX_RUNS=4096,MAX_RUNS_LINE=128,MAX_LABELS=255,vision_objects_default_MIN_AREA=64,pipeline_effective_MIN_AREA=256), frames=[])
panels = []
for name in FILES:
    original = Image.open(SOURCE/name).convert('RGB')
    rgb = np.asarray(original)
    mask = segment(rgb)
    native, rows = audit(mask)
    Image.fromarray(PALETTE[mask]).save(HERE/(Path(name).stem+'_mask.png'))
    np.save(HERE/(Path(name).stem+'_labels.npy'),mask)
    with (HERE/(Path(name).stem+'_row_runs.csv')).open('w',newline='',encoding='utf-8') as f:
        writer=csv.writer(f);writer.writerow(['native_y','runs']);writer.writerows(enumerate(rows))
    # One clearly stated board-size thought experiment, without stretching or rotation.
    small = original.copy();small.thumbnail((1024,600),Image.Resampling.LANCZOS)
    canvas = Image.new('RGB',(1024,600));offset=((1024-small.width)//2,(600-small.height)//2)
    canvas.paste(small,offset)
    fitted, fitrows = audit(segment(canvas))
    canvas.save(HERE/(Path(name).stem+'_fit1024x600.png'))
    Image.fromarray(PALETTE[segment(canvas)]).save(HERE/(Path(name).stem+'_fit1024x600_mask.png'))
    patches = [('red_triangle', (530,785,570,815),1), ('blue_circle',(540,1750,580,1790),3)] if name=='frame_390.png' else [('blue_triangle',(560,970,600,1000),3),('light_green_triangle',(675,995,715,1025),2)]
    patch_data=[]
    for title,(x0,y0,x1,y1),expected in patches:
        values=rgb[y0:y1,x0:x1].astype(np.int16)
        flat=values.reshape(-1,3)
        chosen=mask[y0:y1,x0:x1]
        patch_data.append(dict(name=title,bbox_exclusive=[x0,y0,x1,y1],pixels=int(chosen.size),
                               rgb_mean=[round(float(v),2) for v in flat.mean(axis=0)],
                               expected_color=NAMES[expected],selected_fraction=round(float(np.mean(chosen==expected)),6),
                               mean_G_minus_R=round(float(np.mean(flat[:,1]-flat[:,0])),2),
                               mean_B_minus_G=round(float(np.mean(flat[:,2]-flat[:,1])),2)))
    output['frames'].append(dict(file=str(SOURCE/name),sha256=hashlib.sha256((SOURCE/name).read_bytes()).hexdigest(),
                                 native=native,fit1024x600=fitted,
                                 fit_transform=dict(resampler='Pillow LANCZOS',content_size=list(small.size),offset=list(offset),rotation=0),
                                 manually_selected_interior_patches=patch_data))
    for title,im in [(name+' ORIGINAL',original),(name+' MASK',Image.fromarray(PALETTE[mask]))]:
        thumb=im.copy();thumb.thumbnail((405,720),Image.Resampling.NEAREST)
        panel=Image.new('RGB',(405,748),'white');panel.paste(thumb,(0,28))
        ImageDraw.Draw(panel).text((8,8),title,fill='black');panels.append(panel)
sheet=Image.new('RGB',(1620,748),'white')
for i,panel in enumerate(panels):sheet.paste(panel,(i*405,0))
sheet.save(HERE/'audit_contact.png')
(HERE/'stats.json').write_text(json.dumps(output,ensure_ascii=False,indent=2),encoding='utf-8')
for frame in output['frames']:
    print(Path(frame['file']).name)
    for mode in ['native','fit1024x600']:
        s=frame[mode]
        print(mode,{k:s[k] for k in ['size','selected_pixels','total_runs','max_runs_per_line','provisional_labels','component_count','components_area_ge_64','capacity_exceeded']})
    print('patches',frame['manually_selected_interior_patches'])
