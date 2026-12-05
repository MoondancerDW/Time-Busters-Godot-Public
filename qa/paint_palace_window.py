"""Paint the albedo and isolated lamplight for the native Arabian ogee arch."""
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

WINDOW_KEY = "64x64-26dfeccd819cd545650fdb70"


def paint_window(image):
    size=768
    k=size/64
    sil=Image.new('L',(size,size))
    path=[(31.55,14.1),(32.95,15.55),(35.0,18.20),(37.3,20.4),(38.7,22.15),
          (38.95,24.30),(38.72,26.7),(38.25,28.1),(36.6,30.45),(37.25,31.6),
          (38.60,33.15),(39.30,35.6),(39.55,50.85),(23.05,50.85),(23.10,35.55),
          (23.65,33.2),(24.90,31.6),(26.05,30.5),(24.65,29.15),(23.6,27.70),
          (23.05,25.6),(22.95,22.70),(23.53,21.15),(25.6,19.1),(28.0,17.25)]
    draw=ImageDraw.Draw(sil)
    draw.polygon([(round(x*k),round(y*k)) for x,y in path],fill=255)
    mask=np.asarray(sil.filter(ImageFilter.GaussianBlur(.9)),dtype=float)/255
    halo=np.asarray(sil.filter(ImageFilter.GaussianBlur(1.36*k)),dtype=float)/255
    yy,xx=np.mgrid[:size,:size]
    x=(xx+.5)/k; y=(yy+.5)/k
    # A warm rear wall, with the light below and to one side of the opening.
    # The hanging timber screen screens the brightest region at eye level.
    light=np.exp(-((x-33.7)/7.2)**2-((y-43.7)/10.8)**2)
    top=np.exp(-((x-31)/8.0)**2-((y-24.8)/6.4)**2)
    shade=.56+.44*np.clip((x-23.9)/3.0,0,1)
    shade*=.64+.36*np.clip((50.95-y)/1.2,0,1)
    u=(x-31.8)*.74
    v=(y-22.25)*.72
    lattice=np.minimum(abs((u+v+.5)%3.1-1.55),abs((u-v+.5)%3.1-1.55))
    bar=np.clip((.19-lattice)*9.0,0,1)*(y<30.35)
    rail=np.clip((.45-abs(y-30.3))*7,0,1)
    silhouette=np.maximum(bar,rail)
    shade*=1.0-.86*silhouette
    bare=np.array([78,37,21])+light[:,:,None]*np.array([48,38,18])+top[:,:,None]*np.array([14,9,4])
    wood=np.stack((53+3*np.sin(x*4.7),31+2*np.sin(x*4.7),20+1.1*np.sin(x*4.7)),axis=-1)
    diffuse=bare*shade[:,:,None]*(1-silhouette[:,:,None])+wood*silhouette[:,:,None]
    base=np.asarray(image.convert('RGBA').resize((size,size),Image.Resampling.LANCZOS),dtype=float).copy()
    base[:,:,:3]=base[:,:,:3]*(1-mask[:,:,None])+diffuse*mask[:,:,None]
    emit=(np.array([117,66,32])+light[:,:,None]*np.array([116,113,71])
         +top[:,:,None]*np.array([28,28,17]))*shade[:,:,None]
    glow=emit*mask[:,:,None]
    # Remain black outside the stone arch. A short bounce warms just its reveals.
    glow+=np.maximum(halo-mask,0)[:,:,None]*np.array([63,27,9])
    result=Image.fromarray(np.uint8(np.clip(base,0,255)))
    return result, Image.fromarray(np.uint8(np.clip(glow,0,255)))
