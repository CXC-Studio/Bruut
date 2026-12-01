# Demo render prototype

Rough Blender prototype for Bruut's lift demos and muscle body map. The figure is built from simple shapes to test the look (matte figure on black, working muscles in coral). The real pipeline would swap in a MakeHuman/MPFB model with muscle groups; see `reports/exercise-demos-research.md`.

Runs headless with Blender's Python module (`pip install bpy`, Python 3.13):

```
python -I bench.py <this folder> <output folder>            # 48 PNG frames, 24 fps
python -I bench.py --still 22 <this folder> <output folder> # one frame
python -I bodymap.py <this folder> <output folder>          # front and back map
ffmpeg -framerate 24 -i out/bench_%04d.png -c:v libx264 -pix_fmt yuv420p bench.mp4
```
