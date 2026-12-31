# Sources of the 3D figures

- `d3.ts`: source of `d3/player.js` (exercise player and muscle map). Bundled with esbuild inside a clone of https://github.com/cihataykas/talktofit-3d-exercises
- `map.py`: which library exercise each Azm exercise uses
- `parts.py`: how hard each exercise works every muscle part (3 targets, 2 helps, 1 light)
- `seeds.py`, `seg2.py`, `mkmap.py`: make `d3/body.bin`, the body with its 42 muscle areas
- `ar.txt`: Arabic names of the common mistakes

The scripts keep the paths of the machine they were written on; change them before running.
