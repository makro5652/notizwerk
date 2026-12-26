#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../work
swiftc -swift-version 5 -module-cache-path ../../work/notizcache Sources/Notizwerk/{Model,Tree,School,SyncModel,BookSync,CourseModel,CourseSync,CourseTasks,LibraryWriter,Formula,Brushes,BrushTexture,Laser,Canvas,Mac,Import,Render,Lesson,Extras,Transform,Study,Drawing,Media,Content,Polygons,Editing,Inline,Helpers,Heading,TextBlock,Stickers,Crop,Handwriting,Speech,Backup,Storage}.swift Tests/Sync.swift -o ../../work/SyncTest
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
// Das Testkonto entsteht wie in der Schule: Startpasswort, danach ein eigenes.
let jar=''
const api=async(op,data={})=>{const r=await fetch('http://127.0.0.1:'+srv.address().port+'/api',{method:'POST',headers:{'Content-Type':'application/json','X-Notizwerk':'1',cookie:jar},body:JSON.stringify({op,api:2,...data})})
 if(!r.ok)throw Error(op+' '+await r.text());const c=r.headers.getSetCookie();if(c.length)jar=c.map(x=>x.split(';')[0]).join('; ')}
await api('login',{login:'admin',password})
await api('createUser',{login:'lehrer',name:'Lehrkraft',role:'teacher',password:password+'-start'})
await api('login',{login:'lehrer',password:password+'-start'})
await api('password',{current:password+'-start',password})
// A page the way the browser writes it.
const {page,stroke}=await import(process.cwd()+'/../Notizwerk-Server/public/seite.js')
const drawn=page(randomUUID(),randomUUID(),'Im Browser','Endlos','Punkte')
drawn.page.items.push(stroke('Stift',[[20,20],[30,30]],{color:'0000FF',width:2.5}),stroke('Textmarker',[[100,200],[150,210],[200,200]],{color:'FFD400',width:14}))
try{
 const p=spawn('../../work/SyncTest',['http://127.0.0.1:'+srv.address().port],{stdio:'inherit',env:{...process.env,TEST_PASS:password,BROWSER_PAGE:JSON.stringify(drawn)}})
 process.exitCode=await new Promise(ok=>p.once('exit',code=>ok(code??1)))
}finally{srv.close();rmSync(directory,{recursive:true})}
JS
