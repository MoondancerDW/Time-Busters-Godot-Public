"""Original wing flutters and quiet, audible social chirps for a single nearby flock."""
from array import array
import math
from pathlib import Path
from random import Random
import wave

def bake(path):
    rate=32000
    rng=Random(474)
    pcm=[0.] * int(rate*.89)
    def flutter(start,length):
        low=0.; last_low=0.; slow=0.
        for i in range(int(length*rate)):
            t=i/rate
            low+=.44*(rng.uniform(-1,1)-low); slow+=.075*(low-slow)
            signal=(low-slow)*.81+(low-last_low)*.1
            last_low=low
            env=math.sin(math.pi*t/length)**1.4
            pcm[int(start*rate)+i]+=signal*env*.42
    def chirp(start,length,high,low,level):
        phase=0.
        for i in range(int(length*rate)):
            u=i/rate/length
            phase+=2*math.pi*(low+(high-low)*(1-u)**1.8+math.sin(8*u)*96)/rate
            envelope=math.sin(math.pi*u)**1.3
            pcm[int(start*rate)+i]+=level*envelope*(math.sin(phase)+.14*math.sin(2*phase))
    for start in [.01,.083,.164,.281,.417,.515,.641]:
        flutter(start,rng.uniform(.052,.104))
    for call in [(.106,.064,4400,2460,.105),(.234,.047,4040,2690,.082),(.422,.072,4620,2870,.091),(.701,.045,3820,2360,.045)]:
        chirp(*call)
    with wave.open(str(path),'wb') as out:
        out.setparams((1,2,rate,0,'NONE','not compressed'))
        out.writeframes(array('h',(round(x*31800) for x in pcm)).tobytes())

if __name__=='__main__':
    bake(Path(__file__).resolve().parents[1]/'project/remaster/visuals/window_bats.wav')