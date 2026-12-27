// frames of the clip itself: node shots.js [seconds...] or [beat-beat...]   nothing = all of them
const {chromium}=require('playwright'),fs=require('fs');process.chdir(__dirname);const FPS=60,N=Math.round(60*60/135*FPS)
;(async()=>{const A=process.argv.slice(2),part=A.filter(a=>a.includes('-')).map(a=>a.split('-').map(x=>x*FPS*60/135)),at=part.length?[]:A.map(Number),b=await chromium.launch({args:['--allow-file-access-from-files']});fs.mkdirSync('build/clip',{recursive:true})
 const open=async()=>{const p=await b.newPage({viewport:{width:972,height:1296},deviceScaleFactor:1.5});p.on('pageerror',e=>{console.error(e);process.exit(1)});await p.goto('file://'+__dirname+'/scene.html');await p.evaluate(()=>window.ready.then(()=>0));return p}
 if(at.length){const p=await open();for(const t of at){await p.evaluate(t=>render(t),t);await p.screenshot({path:`build/s-${t}.png`})}}
 else{let i=0;await Promise.all([0,1,2,3].map(async()=>{const p=await open();while(i<N){const f=i++;if(part.length&&!part.some(([a,b])=>f>=a-1&&f<=b))continue;await p.evaluate(t=>render(t),f/FPS+1e-4);await p.screenshot({path:`build/clip/${String(f).padStart(4,'0')}.jpg`,type:'jpeg',quality:94})}}))}
 await b.close()})()
