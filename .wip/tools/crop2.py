import sys
from PIL import Image
repo='/home/user/keikai-flutter'; before=sys.argv[1]; rel=sys.argv[2]
x0,y0,x1,y1=map(int,sys.argv[3:7]); out=sys.argv[7]; z=int(sys.argv[8]) if len(sys.argv)>8 else 1
a=Image.open(f'{before}/{rel}').convert('RGB').crop((x0,y0,x1,y1)); b=Image.open(f'{repo}/{rel}').convert('RGB').crop((x0,y0,x1,y1))
w,h=a.size
im=Image.new('RGB',(w,h*2+6),(255,0,255)); im.paste(a,(0,0)); im.paste(b,(0,h+6))
if z>1: im=im.resize((im.width*z,im.height*z),Image.NEAREST)
im.save(out); print(out, im.size)
