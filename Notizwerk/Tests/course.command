#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work
swiftc -swift-version 5 -module-cache-path ../../work/notizcache Sources/Notizwerk/{Model,Tree,School,SyncModel,BookSync,CourseModel,CourseSync,LibraryWriter,Formula,Brushes,Canvas,Mac,Import,Render,Lesson,Extras,Transform,Study,Drawing,Media,Content,Polygons,Editing,Inline,Helpers,Stickers,Crop,Handwriting,Speech,Backup,Storage}.swift Tests/Course.swift -o ../../work/CourseTest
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
try{
 const p=spawn('../../work/CourseTest',['http://127.0.0.1:'+srv.address().port],{stdio:'inherit',env:{...process.env,TEST_PASS:password}})
 process.exitCode=await new Promise(ok=>p.once('exit',code=>ok(code??1)))
}finally{srv.close();rmSync(directory,{recursive:true})}
JS
