"""A seamless overlay for the grass material IDs surveyed on the actual ground."""
from pathlib import Path
import math,random,sys
from PIL import Image,ImageDraw
def main():
    randomizer=random.Random(8357)
    size=512
    # Draw onto a wrapped apron. Alpha controls the strength of the engraved brush stroke.
    image=Image.new('RGBA',(size,size),(254,254,254,0))
    pen=ImageDraw.Draw(image)
    for i in range(510):
        x=randomizer.randrange(size); y=randomizer.randrange(size)
        wind=.7+math.sin(x*math.tau/size)*.25+math.cos(y*math.tau/size)*.15
        for j in range(randomizer.randint(2,4)):
            dx=randomizer.uniform(-4.6,4.6); dy=randomizer.uniform(-1.6,1.6)
            reach=randomizer.uniform(4,11)
            end=dx+wind*reach*.45
            half=randomizer.uniform(.65,1.4)
            shape=[(x+dx-half,y+dy),(x+dx*.9-half*.65,y+dy-reach*.4),
                   (x+end+dx*.45,y+dy-reach),(x+dx+half,y+dy-.5)]
            val=randomizer.randrange(132,194)
            alpha=randomizer.randrange(89,128)
            for offx in (-size,0,size):
                for offy in (-size,0,size):
                    shifted=[(a+offx,b+offy) for a,b in shape]
                    pen.polygon(shifted,fill=(val+4,min(255,val+13),val,alpha))
    image.save(Path(sys.argv[1]))
if __name__=='__main__':main()
