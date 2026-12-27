// needs node + playwright, ffmpeg, python3 with numpy + pillow, and the inter display font
// node render.js            the whole video
// node render.js 0 4.5 9    just those moments, as stills in build/
// node render.js 8-12 16-24   redo only those seconds, then encode
const {chromium}=require('playwright'),fs=require('fs'),path=require('path'),{execFileSync:x,spawn}=require('child_process')
process.chdir(__dirname);fs.mkdirSync('build',{recursive:true})
for(const c of ['ask','notch','loads','rain','terminal']){const d='build/'+c;if(!fs.existsSync(d)){fs.mkdirSync(d);x('ffmpeg',['-v','error','-i','../media/'+c+'.mp4','-q:v','2',d+'/%03d.jpg'])}}
if(!fs.existsSync('build/cut'))x('python3',['cutout.py','build/notch','build/cut'])
fs.writeFileSync('build.html',fs.readFileSync('scene.html','utf8').replace('CLIPS/','build/'))
;(async()=>{const b=await chromium.launch({args:['--allow-file-access-from-files']}),FPS=30,D=31,args=process.argv.slice(2),part=args.filter(a=>a.includes('-')).map(a=>a.split('-').map(Number)),at=part.length?[]:args.map(Number)
 const open=async()=>{const p=await b.newPage({viewport:{width:1080,height:1920}});p.on('pageerror',e=>{console.error(e);process.exit(1)});await p.goto('file://'+path.resolve('build.html'),{waitUntil:'load'});await p.evaluate(()=>document.fonts.ready);return p}
 if(at.length){const p=await open();for(const t of at){await p.evaluate(t=>render(t),t);await p.screenshot({path:`build/still-${t}.png`})}await b.close();fs.unlinkSync('build.html');return}
 x('python3',['sound.py','build/sound.wav'])
 const n=FPS*D,dir='build/frames';fs.mkdirSync(dir,{recursive:true});let i=0
 if(!part.length)for(const f of fs.readdirSync(dir))fs.unlinkSync(dir+'/'+f)
 await Promise.all([0,1,2,3].map(async()=>{const p=await open();while(i<n){const f=i++;if(part.length&&!part.some(([a,b])=>f>=a*FPS&&f<b*FPS))continue;await p.evaluate(t=>render(t),f/FPS+1e-4);await p.screenshot({path:`${dir}/${String(f).padStart(4,'0')}.jpg`,type:'jpeg',quality:96})}}))
 await b.close();fs.unlinkSync('build.html')
 x('ffmpeg',['-v','error','-y','-framerate',''+FPS,'-i',dir+'/%04d.jpg','-i','build/sound.wav','-vf','hue=s=0,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-c:v','libx264','-crf','17','-preset','slow','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-af','loudnorm=I=-14:TP=-1.5:LRA=9','-ar','48000','-c:a','aac','-b:a','256k','-movflags','+faststart','-t',''+D,'potassium-tiktok.mp4'])
})()
