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
import {createServer} from 'node:http'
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
// In front of the server: adds a licence to the answers and refuses what the test asks for.
const license={plan:'frei',title:'Frei',state:'active',until:0,books:2,booksUsed:2,storage:524288000,used:1000,features:['sync','webapp']}
let deny=[],refused=0
const gate=createServer(async(q,r)=>{
 const parts=[];for await(const c of q)parts.push(c)
 const send=(status,x)=>{r.writeHead(status,{'Content-Type':'application/json'});r.end(JSON.stringify(x))}
 if(q.url.startsWith('/test?')){deny=q.url.slice(6).split(',');return send(200,{refused})}
 const op=q.url==='/api'?JSON.parse(Buffer.concat(parts)).op:q.method==='POST'?'upload':'download'
 if(deny.includes(op)){refused++;return send(402,{error:'Das ist in deinem Tarif nicht enthalten.',code:'license',feature:'books'})}
 const headers=Object.fromEntries(['cookie','content-type','x-notizwerk'].filter(h=>q.headers[h]).map(h=>[h,q.headers[h]]))
 const a=await fetch('http://127.0.0.1:'+srv.address().port+q.url,{method:q.method,headers,...(q.method==='POST'&&{body:Buffer.concat(parts)})})
 for(const c of a.headers.getSetCookie())r.appendHeader('Set-Cookie',c)
 if(a.ok&&['login','resume','me'].includes(op))return send(200,{...await a.json(),license})
 r.writeHead(a.status,{'Content-Type':a.headers.get('content-type')??'application/json'});r.end(Buffer.from(await a.arrayBuffer()))
})
await new Promise(ok=>gate.listen(0,'127.0.0.1',ok))
try{
 const p=spawn('../../work/SyncTest',['http://127.0.0.1:'+srv.address().port,'http://127.0.0.1:'+gate.address().port],{stdio:'inherit',env:{...process.env,TEST_PASS:password,BROWSER_PAGE:JSON.stringify(drawn)}})
 process.exitCode=await new Promise(ok=>p.once('exit',code=>ok(code??1)))
}finally{gate.close();srv.close();rmSync(directory,{recursive:true})}
JS
