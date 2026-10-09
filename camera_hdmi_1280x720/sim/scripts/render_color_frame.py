"""Render the RTL HDMI raster and audit recorded source provenance."""
from pathlib import Path
import argparse
import hashlib
import json
from PIL import Image

parser = argparse.ArgumentParser()
parser.add_argument('--run', type=Path, default=Path(__file__).resolve().parents[1] / 'color_regression')
args = parser.parse_args()
pixels = args.run.joinpath('color_fullframe.hex').read_text().split()
if len(pixels) != 1280 * 720:
    raise SystemExit(f'Incomplete raster: {len(pixels)} pixels')
im = Image.frombytes('RGB', (1280, 720), bytes.fromhex(''.join(pixels)))
im.save(args.run / 'color_fullframe.png')
im.crop((128, 60, 1152, 660)).save(args.run / 'color_camera_window.png')
manifest = json.loads((args.run / 'compiled_sources.json').read_text(encoding='utf-8-sig'))
changed = [entry['Path'] for entry in manifest
           if hashlib.sha256(Path(entry['Path']).read_bytes()).hexdigest().upper() != entry['SHA256']]
(args.run / 'source_freshness.json').write_text(json.dumps({'matches_current_rtl': not changed, 'changed': changed}, indent=2))
print(f'Rendered 1280x720; current RTL matches compilation: {not changed}')
