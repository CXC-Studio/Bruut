# Renders the splash's 0 s frame (S-AE: the app icon's mark, plates on, 180 pt wide,
# its middle 26 pt over the screen's middle; SplashScript.markWidth and markLift) as the
# launch screen's image, Resources/Launch.xcassets/LaunchMark. iOS centres the image on
# the screen (UIImageRespectsSafeAreaInsets: false), so the image is the mark with 52 pt
# of clear space under it. Usage: python3 Scripts/launch-mark.py <out dir>
import re, sys, os, json
from PIL import Image, ImageDraw
plates = [
 "M149.43,370.26 Q151.47,359.79 162.13,359.79 L220.79,359.79 Q231.45,359.79 229.41,370.26 L178.84,630.46 Q176.80,640.93 166.14,640.93 L107.48,640.93 Q96.82,640.93 98.86,630.46 Z",
 "M278.09,319.36 Q280.12,308.89 290.79,308.89 L351.86,308.89 Q362.52,308.89 360.49,319.36 L290.12,681.36 Q288.09,691.83 277.43,691.83 L216.35,691.83 Q205.69,691.83 207.72,681.36 Z",
 "M409.16,268.46 Q411.20,258.00 421.86,258.00 L492.63,258.00 Q503.29,258.00 501.26,268.46 L411.11,732.26 Q409.07,742.72 398.41,742.72 L327.64,742.72 Q316.97,742.72 319.01,732.26 Z"]
b = "M540.41,266.56 Q542.07,258.00 550.80,258.00 L803.83,258.00 Q809.64,258.00 813.34,262.48 L891.84,357.72 Q895.54,362.21 894.43,367.92 L882.61,428.73 Q881.50,434.44 876.75,437.79 L809.88,484.89 Q805.12,488.24 809.00,492.58 L855.39,544.50 Q859.27,548.83 858.16,554.54 L840.02,647.82 Q838.91,653.53 834.65,657.49 L746.83,738.77 Q742.57,742.72 736.75,742.72 L456.58,742.72 Q447.85,742.72 449.52,734.16 L471.72,619.93 Q473.39,611.36 482.11,611.36 L697.33,611.36 Q711.87,611.36 714.65,597.09 L722.48,556.81 Q725.25,542.53 710.71,542.53 L495.49,542.53 Q486.76,542.53 488.43,533.97 L506.77,439.61 Q508.44,431.04 517.16,431.04 L727.05,431.04 Q741.59,431.04 744.36,416.77 L751.06,382.30 Q753.84,368.03 739.30,368.03 L529.41,368.03 Q520.68,368.03 522.35,359.46 Z"
def flat(d, dx):
    toks = re.findall(r'[MLQZ]|-?\d+(?:\.\d+)?', d.replace(',', ' '))
    pts=[]; i=0; cur=None
    while i < len(toks):
        t=toks[i]
        if t=='M' or t=='L':
            cur=(float(toks[i+1])+dx, float(toks[i+2])); pts.append(cur); i+=3
        elif t=='Q':
            c=(float(toks[i+1])+dx, float(toks[i+2])); e=(float(toks[i+3])+dx, float(toks[i+4]))
            for k in range(1,13):
                u=k/12; pts.append(((1-u)**2*cur[0]+2*(1-u)*u*c[0]+u*u*e[0], (1-u)**2*cur[1]+2*(1-u)*u*c[1]+u*u*e[1]))
            cur=e; i+=5
        else: i+=1
    return pts
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
minx, miny, w = 96.82, 258.0, 798.72
offs = [0, 0, 0]  # the plates on, as the icon draws them
shift = 0
lift = 26  # the mark's middle over the screen's middle
for scale, name in [(2, 'launch-mark@2x.png'), (3, 'launch-mark@3x.png')]:
    W_pt = 180 * (w + 2 * shift) / w   # room both sides, so the mark sits at the centre
    H_pt = 180 * 484.72 / w
    pad_bottom = 2 * lift
    SS = 4
    k = 180 / w * scale * SS
    # An even number of pixels high, so iOS centres it on whole pixels.
    H_px = int(round((H_pt + pad_bottom) * scale / 2)) * 2
    img = Image.new('RGBA', (round(W_pt * scale) * SS, H_px * SS), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    for d, o in list(zip(plates, offs)) + [(b, 0)]:
        poly = [((x - minx + shift) * k, (y - miny) * k) for x, y in flat(d, o)]
        dr.polygon(poly, fill=(255, 42, 20, 255))
    img = img.resize((img.width // SS, img.height // SS), Image.LANCZOS)
    img.save(os.path.join(out, name))
    print(name, img.size)
