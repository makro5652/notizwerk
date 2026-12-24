#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work/Icon.iconset ../Testmaterial
python3 - <<'PY'
import wave,struct,math
with wave.open('../Testmaterial/Testton.wav','wb') as w:
 w.setparams((1,2,44100,0,'NONE','NONE'))
 w.writeframes(b''.join(struct.pack('<h',int(2800*math.sin(2*math.pi*(330 if i<44100 else 440)*i/44100)*min(1,(i%44100)/400,(44100-i%44100)/400))) for i in range(88200)))
PY
swiftc -module-cache-path ../../work/notizcache Sources/Notizwerk/{Model,Canvas,Import,Render,Lesson,Extras,Transform,Study,Drawing,Media,Content,Polygons,Editing,Inline,Helpers}.swift Tests/Smoke.swift -o ../../work/Smoke
../../work/Smoke
python3 - <<'PY'
import struct,pathlib
def chunk(k,data): return k.encode()+struct.pack('>I',len(data)+8)+data
data=b''
for name,size in [('icp4',16),('icp5',32),('icp6',64),('ic07',128),('ic08',256),('ic09',512),('ic10',1024)]:
 s=size if size not in (64,1024) else size//2
 suffix='@2x' if size!=s else ''
 data+=chunk(name,pathlib.Path(f'../../work/Icon.iconset/icon_{s}x{s}{suffix}.png').read_bytes())
pathlib.Path('Icon.icns').write_bytes(chunk('icns',data))
PY
