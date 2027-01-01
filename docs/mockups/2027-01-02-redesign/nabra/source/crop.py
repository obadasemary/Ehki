import struct, sys
from PIL import Image
a = Image.open(sys.argv[1]).convert('RGBA'); a = a.crop(a.getchannel('A').getbbox()); a.convert('RGB').save(sys.argv[2], optimize=True); print(sys.argv[2].split('/')[-1], a.size)
