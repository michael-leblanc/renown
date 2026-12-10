// House 1 and a grass tile for the live 3D characters test (game/client/experiments/live3d), as separate pictures so the
// game sorts a character in front of or behind the house. Run from the repo root:
//   node scripts/art/live3d/house1.mjs     writes game/client/experiments/live3d/local/ (git-ignored: bought art)
// house1.json: the picture's anchor (ax, ay) is the middle of the house's last tile (w-1, d-1), its front corner tile, as
// buildings.mjs composes it; w and d are its size in tiles. Tile (i, j) is at anchor + ((i - j) * 64, (i + j) * 32) with
// i, j counted back from that tile (both 0 or less).
import { mkdirSync, writeFileSync, copyFileSync } from 'fs';
import { writePng } from '../png.mjs';
import { DRAFTS, compose, TILES } from '../buildings.mjs';
const out = 'game/client/experiments/live3d/local/';
mkdirSync(out, { recursive: true });
const b = DRAFTS['House 1, stone and red tile'], c = compose(b);
writePng(out + 'house1.png', c.rgba, c.width, c.height);
writeFileSync(out + 'house1.json', JSON.stringify({ ax: c.ax, ay: c.ay, w: b.w, d: b.d, width: c.width, height: c.height }));
copyFileSync(TILES + 'Ground A2_S.png', out + 'grass.png');
copyFileSync(TILES + 'Ground A1_S.png', out + 'dirt.png');
console.log(`wrote ${out}house1.png ${c.width} x ${c.height}, anchor ${c.ax},${c.ay}, ${b.w} x ${b.d} tiles`);
