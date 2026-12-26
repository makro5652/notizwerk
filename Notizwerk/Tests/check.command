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
swiftc -module-cache-path ../../work/notizcache Sources/Notizwerk/{Model,Tree,School,SyncModel,BookSync,CourseModel,CourseSync,CourseTasks,LibraryWriter,Formula,Brushes,BrushTexture,Laser,Canvas,Mac,Import,Render,Lesson,Extras,Transform,Study,Drawing,Media,Content,Polygons,Editing,Inline,Helpers,Heading,TextBlock,Stickers,Crop,Handwriting,Speech,Palette,Backup}.swift Tests/Smoke.swift Tests/TextBlocks.swift -o ../../work/Smoke
../../work/Smoke
