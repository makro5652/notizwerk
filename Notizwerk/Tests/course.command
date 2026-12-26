#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work
swiftc -swift-version 5 -module-cache-path ../../work/notizcache Sources/Notizwerk/{Model,Tree,School,SyncModel,BookSync,CourseModel,CourseSync,CourseTasks,LibraryWriter,Formula,Brushes,BrushTexture,Laser,Canvas,Mac,Import,Render,Lesson,Extras,Transform,Study,Drawing,Media,Content,Polygons,Editing,Inline,Helpers,Heading,TextBlock,Stickers,Crop,Handwriting,Speech,Backup,Storage}.swift Tests/Course.swift Tests/CourseDaily.swift -o ../../work/CourseTest
# The server of 0.18 from the history, to check that nothing gets lost with it.
export OLD_SERVER=""
if git cat-file -e 7daa96a 2>/dev/null; then
  OLD_SERVER="$(mktemp -d)"
  git -C .. archive 7daa96a Notizwerk-Server | tar -x -C "$OLD_SERVER"
  cp -R ../Notizwerk-Server/node_modules "$OLD_SERVER/Notizwerk-Server/"
  trap 'rm -rf "$OLD_SERVER"' EXIT
fi
cd ../Notizwerk-Server
node --input-type=module <<'JS'
import {app} from './server.mjs'
import {randomUUID} from 'node:crypto'
import {mkdtempSync,rmSync} from 'node:fs'
import {spawn} from 'node:child_process'
import {tmpdir} from 'node:os'
const directory=mkdtempSync(tmpdir()+'/nw-'),password=randomUUID()
const srv=await app({directory,password,local:true,admin:'admin'})
await new Promise(ok=>srv.listen(0,'127.0.0.1',ok))
const args=['http://127.0.0.1:'+srv.address().port]
let old,oldDirectory
if(process.env.OLD_SERVER){
 const {app:before}=await import(process.env.OLD_SERVER+'/Notizwerk-Server/server.mjs')
 oldDirectory=mkdtempSync(tmpdir()+'/nw-old-')
 old=await before({directory:oldDirectory,password,local:true,admin:'admin'})
 await new Promise(ok=>old.listen(0,'127.0.0.1',ok))
 args.push('http://127.0.0.1:'+old.address().port)
}
try{
 const p=spawn('../../work/CourseTest',args,{stdio:'inherit',env:{...process.env,TEST_PASS:password}})
 process.exitCode=await new Promise(ok=>p.once('exit',code=>ok(code??1)))
}finally{srv.close();rmSync(directory,{recursive:true});if(old){old.close();rmSync(oldDirectory,{recursive:true})}}
JS
