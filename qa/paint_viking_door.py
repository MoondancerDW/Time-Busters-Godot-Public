"""Reconstruct the small plank door painted into the Norse stone house sheet."""
import numpy as np
from PIL import Image, ImageDraw

DOOR_KEY = '96x48-1b1608757e37b823006f3301'


def paint_door(image):
    # Work in the native 96x48 UV drawing so the same asset fits every house.
    # The door itself only occupied about 14x19 texels before reconstruction.
    scale = 16
    size = (96*scale, 48*scale)
    base = image.convert('RGBA').resize(size, Image.Resampling.LANCZOS)
    yy, xx = np.mgrid[:size[1], :size[0]]
    x, y = (xx+.5)/scale, (yy+.5)/scale
    colors = np.asarray(base, dtype=float).copy()
    def smooth(v):
        t = np.clip(v, 0, 1)
        return t*t*(3-2*t)
    def paint(mask, rgb):
        nonlocal colors
        a = np.clip(mask,0,1)[:,:,None]
        colors[:,:,:3] = colors[:,:,:3]*(1-a) + rgb*a
    def rect(x0,y0,x1,y1):
        return smooth((x-x0)*scale)*smooth((x1-x)*scale)*smooth((y-y0)*scale)*smooth((y1-y)*scale)
    def timber(mask, across, along, tone, seed):
        # Growth lines curl toward the occasional knot, with irregular earlywood
        # bands at intervals which remain readable below maximum texture detail.
        knot = np.sin(along*.31+seed)*np.exp(-((along-10-seed%13)/2.9)**2)
        phase = across*8.3+np.sin(along*.42+seed)*.55+.3*np.sin(along*.83)+1.8*knot
        bands = 3.3*np.sin(phase) - 8.5*np.exp(-((np.sin(phase*.40))/.24)**2)
        bands += 1.7*np.sin(across*30+along*.55+seed) + 2.7*np.cos(along*1.2+across*.61)
        rgb = np.array(tone) + bands[:,:,None]*np.array([1,.77,.50])
        paint(mask,rgb)
    # Cover just the dark silhouette of the original door, keeping the adjacent stone.
    outer = rect(33.8,26.4,60.3,48.3)
    paint(outer,np.array([43,28,20]))
    left,right,top = 40.05,53.93,28.23
    panels = [left,42.92,45.58,48.46,51.27,right]
    for i,(a,b) in enumerate(zip(panels,panels[1:])):
        t = [0,8,-5,4,-2][i]
        mask = rect(a,top,b,48.3)
        timber(mask,x-a,y-top,(116+t,75+t*.7,43+t*.5),i+4)
        bevel = np.exp(-((x-a-.13)/.095)**2)*16 - np.exp(-((b-x-.08)/.110)**2)*29
        # A gradual shadow directly below the lintel; the lower boards show foot wear.
        lighting = bevel - np.exp(-(np.maximum(y-top,0)/1.20))*19 + 4*smooth((y-44)/4)
        colors[:,:,:3] += (mask*lighting)[:,:,None]*np.array([1,.78,.58])
    for a,b,grain_seed in ((34.0,39.8,7),(54.2,60.0,3)):
        beam = rect(a,26.0,b,48.3)
        timber(beam,x-a,y-26,(97,63,38),grain_seed)
        dry_edge = np.exp(-((x-a-.30)/.19)**2)*18 - np.exp(-((x-b+.30)/.23)**2)*20
        colors[:,:,:3] += (beam*dry_edge)[:,:,None]*np.array([1,.81,.60])
    lintel = rect(30.9,21.6,63.0,28.65)
    timber(lintel,y-21.6,x-30.9,(119,79,48),9)
    edge = np.exp(-((y-22.0)/.20)**2)*18 - 32*smooth((y-27.1)/1.42)
    colors[:,:,:3] += (lintel*edge)[:,:,None]*np.array([1,.80,.62])
    result=Image.fromarray(np.uint8(np.clip(np.rint(colors),0,255)))
    d=ImageDraw.Draw(result)
    def pts(coords):
        return [(round(a*scale),round(b*scale)) for a,b in coords]
    def line(points,color,width):
        d.line(pts(points),fill=color,width=max(1,round(scale*width)),joint="curve")
    def disk(cx,cy,r,color):
        d.ellipse(pts([(cx-r,cy-r),(cx+r,cy+r)]),fill=color)
    # Two shallow forged straps, tapered and peened, and a hanging ring latch.
    for row in [32.6,42.95]:
        hinge=[(39.0,row-.52),(45.8,row-.31),(47.90,row),(45.8,row+.31),(39.0,row+.52)]
        d.polygon(pts(hinge),fill='#37332e')
        line(hinge[:3], '#817968', .12)
        for px in [39.9,42.48,45.3]:
            disk(px,row,.20,'#292724');disk(px-.055,row-.055,.11,'#908875')
        line([(39.35,row-.68),(39.35,row+.68)],'#4e4b43',.45)
        line([(39.23,row-.56),(39.23,row+.53)],'#91846f',.10)
    d.polygon(pts([(51.5,36.75),(52.20,37.42),(51.5,38.25),(50.80,37.42)]),fill='#484139')
    ring=pts([(50.62,37.50),(52.30,39.70)])
    d.ellipse(ring,outline='#282622',width=round(.35*scale))
    d.arc(ring,118,282,fill='#887e6e',width=round(.15*scale))
    disk(51.45,37.57,.29,'#584f44');disk(51.40,37.48,.14,'#9a8c74')
    # Pin heads and a restrained zig-zag notch belong on the lintel, not the leaf.
    for px in (34.8,58.6):
        for py in (23.2,26.9):
            disk(px,py,.31,'#513c2c');disk(px-.05,py-.08,.16,'#8c6845')
    braid=[(37.7+i*1.48,24.52+(i%2)*1.0) for i in range(14)]
    line([(a,b+.14) for a,b in braid],'#a17c54',.14)
    line(braid,'#66462d',.19)
    return result
