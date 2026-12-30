"use strict";
const $=id=>document.getElementById(id), C=BeatCore, audio=$("audio");
const tracks=[]; let selected=-1, selectedNote=-1, busy=false, viewStart=0, viewSpan=30, cursor=0, url="", worker=null;
const colors=["#68d3ff","#54e5d6","#a7f3a4","#f7ca75","#dba3ff"];
const fmt=s=>{s=Math.max(0,Math.floor(s||0));return Math.floor(s/60)+":"+String(s%60).padStart(2,"0");};
const track=()=>tracks[selected];
function status(message,kind=""){ $("status").textContent=message;$("status").className=kind; }
function error(e){status(e.message||String(e),"error");}
function safe(fn){return (...args)=>{try{fn(...args);}catch(e){error(e);}};}
function button(id,fn){$(id).addEventListener("click",safe(fn));}
function serialize(t){return {title:t.title,artist:t.artist,duration:t.duration,audio:t.audio,bpm:t.bpm,beat_offset:t.phase,chart_difficulty:t.difficulty,notes:t.notes.map(n=>({...n}))};}
function download(list){
  if(busy)throw Error("Wait for music analysis to finish.");
  if(!list.length)throw Error("Import music first.");
  const manifest={version:1,tracks:list.map(t=>{const x=serialize(t);C.validate(x);return x;})};
  const data=JSON.stringify(manifest,null,2)+"\n";
  if(new Blob([data]).size>4*1024*1024)throw Error("Playlist exceeds the game's 4 MiB limit. Export fewer songs.");
  const link=document.createElement("a"),href=URL.createObjectURL(new Blob([data],{type:"application/json"}));
  link.href=href;link.download="library.json";link.click();setTimeout(()=>URL.revokeObjectURL(href),1000);
  const missing=list.filter(t=>!t.file).length;
  status("Exported "+list.length+" track(s). Keep library.json beside the original audio files."+(missing?" "+missing+" track(s) must be relinked or copied manually.":""),"success");
}
function names(file){const stem=file.name.replace(/\.[^.]+$/,""), parts=stem.split(" - ");return parts.length>1?[parts.shift(),parts.join(" - ")]:["",stem];}
function analyze(file){
  return (async()=>{
    // Decode directly to a lower sample rate to keep batch processing bounded.
    if(file.size>150*1024*1024)throw Error("File exceeds 150 MiB analysis limit.");
    const ctx=new OfflineAudioContext(1,1,11025), buffer=await ctx.decodeAudioData(await file.arrayBuffer());
    if(buffer.duration<4||buffer.duration>3600)throw Error("Audio must be 4–3600 seconds.");
    const samples=new Float32Array(buffer.length);
    for(let ch=0;ch<buffer.numberOfChannels;ch++){const src=buffer.getChannelData(ch);for(let i=0;i<samples.length;i++)samples[i]+=src[i]/buffer.numberOfChannels;}
    const result=await new Promise((resolve,reject)=>{
      worker=new Worker("worker.js");
      worker.onmessage=({data})=>{worker.terminate();worker=null;data.error?reject(Error(data.error)):resolve(data.result);};
      worker.onerror=(event)=>{worker.terminate();worker=null;reject(Error(event.message||"Analysis worker failed."));};
      worker.postMessage({samples,rate:buffer.sampleRate},[samples.buffer]);
    });
    return {duration:buffer.duration,analysis:result};
  })();
}
async function importFiles(files){
  if(busy){status("Analysis is already running.","error");return;}
  const filtered=[...files].filter(f=>/\.(mp3|ogg|wav)$/i.test(f.name));
  if(!filtered.length){status("No supported audio files found.","error");return;}
  busy=true;renderList();let added=0;const failures=[];
  try{
    for(const [i,file] of filtered.entries()){
      status("Analyzing "+(i+1)+"/"+filtered.length+": "+file.name);
      try{
        if(tracks.some(t=>t.audio===file.name&&t.file))throw Error("Filename already imported; rename duplicates.");
        const existing=tracks.find(t=>t.audio===file.name&&!t.file);
        const {duration,analysis}=await analyze(file);
        if(existing){
          if(Math.abs(existing.duration-duration)>2)throw Error("Audio duration differs from imported chart.");
          existing.file=file;existing.analysis=analysis;if(tracks[selected]===existing)attachAudio(existing);
        }else{
          const [artist,title]=names(file);
          const t={artist,title,audio:file.name,file,duration,analysis,bpm:analysis.bpm,phase:analysis.phase,rpm:C.clamp(Math.round(analysis.bpm/2),50,110),difficulty:"standard"};
          t.notes=C.generate(duration,analysis,t);C.validate(serialize(t));tracks.push(t);if(selected<0)selectTrack(0);
        }
        added++;renderList();
      }catch(e){failures.push(file.name+": "+e.message);}
    }
  }finally{busy=false;renderList();if(track())renderEditor(false);}
  status(added+" audio file(s) ready"+(failures.length?". "+failures.join(" | "):". Select a track to edit."),failures.length?"error":"success");
}
async function importLibrary(file){
  if(!file||busy)return;
  try{
    if(file.size>4*1024*1024)throw Error("Library exceeds 4 MiB.");
    const data=JSON.parse(await file.text());
    if(data.version!==1||!Array.isArray(data.tracks)||!data.tracks.length)throw Error("Expected a version-1 chart library.");
    const incoming=data.tracks.map(t=>{
      const chart={...t,artist:t.artist??"",notes:t.notes?.map(n=>({...n,rpm:n.rpm??80,hold:n.hold??0}))};
      C.validate(chart);
      return {...chart,bpm:Number.isFinite(t.bpm)?t.bpm:120,phase:Number.isFinite(t.beat_offset)?t.beat_offset:0,rpm:chart.notes[0].rpm,difficulty:["easy","standard","hard"].includes(t.chart_difficulty)?t.chart_difficulty:"standard",analysis:null,file:null};
    });
    if(tracks.length&&!confirm("Replace the current playlist? Export unsaved edits first."))return;
    tracks.splice(0,tracks.length,...incoming);selectTrack(0);
    status("Opened "+tracks.length+" chart(s). Import matching MP3/OGG/WAV files to enable preview and analysis.","success");
  }catch(e){error(e);}
}
function attachAudio(t){
  audio.pause();audio.removeAttribute("src");audio.load();if(url)URL.revokeObjectURL(url);url="";
  if(t.file){url=URL.createObjectURL(t.file);audio.src=url;audio.load();}
  $("play").disabled=!t.file;
}
function selectTrack(i){
  selected=i;selectedNote=-1;cursor=0;viewStart=0;viewSpan=30;
  if(track())attachAudio(track());else {audio.pause();audio.removeAttribute("src");audio.load();if(url)URL.revokeObjectURL(url);url="";}
  renderList();renderEditor(true);
}
function move(i,delta){if(busy)return;const j=i+delta;if(j<0||j>=tracks.length)return;const active=track();[tracks[i],tracks[j]]=[tracks[j],tracks[i]];selected=tracks.indexOf(active);renderList();}
function renderList(){
  const list=$("track-list");list.replaceChildren();
  tracks.forEach((t,i)=>{
    const item=document.createElement("div");item.className="track"+(i===selected?" active":"");
    const select=document.createElement("button");select.className="track-select";select.setAttribute("aria-current",i===selected?"true":"false");
    const title=document.createElement("strong");title.textContent=t.title;
    const meta=document.createElement("small");meta.textContent=(t.artist?t.artist+" · ":"")+fmt(t.duration)+" · "+t.bpm+" BPM";
    const extra=document.createElement("small");extra.textContent=t.notes.length+" notes · "+(t.file?"audio ready":"relink audio");
    select.append(title,meta,extra);select.onclick=()=>selectTrack(i);
    const actions=document.createElement("div");actions.className="order";
    for(const [symbol,delta,label] of [["↑",-1,"Move up"],["↓",1,"Move down"],["×",0,"Remove track"]]){
      const b=document.createElement("button");b.textContent=symbol;b.setAttribute("aria-label",label+" "+t.title);
      b.disabled=busy||(delta===-1&&i===0)||(delta===1&&i===tracks.length-1);
      b.onclick=()=>{if(delta)move(i,delta);else if(confirm("Remove "+t.title+" from playlist?")){const active=track();tracks.splice(i,1);if(active===t)selectTrack(Math.min(i,tracks.length-1));else{selected=tracks.indexOf(active);renderList();}}};actions.append(b);
    }
    item.append(select,actions);list.append(item);
  });
  $("summary").textContent=tracks.length+" tracks · "+fmt(tracks.reduce((a,t)=>a+t.duration,0));
  $("export").disabled=busy||!tracks.length;
}
function renderEditor(reset){
  const t=track();$("empty").hidden=!!t;$("editor").hidden=!t;if(!t)return;
  $("song-title").textContent=t.title;$("song-meta").textContent=(t.artist||"Unknown artist")+" · "+fmt(t.duration)+" · "+t.audio;
  $("note-count").textContent=t.notes.length;$("change-count").textContent=t.notes.filter((n,i)=>i&&n.lane!==t.notes[i-1].lane).length;
  if(reset){for(const k of ["title","artist","bpm","phase","rpm","difficulty"])$(k).value=t[k];selectedNote=-1;$("note-time").value=.5;$("note-rpm").value=t.rpm;$("note-hold").value=0;}
  $("regen").disabled=busy||!t.analysis;$("reanalyze").disabled=busy||!t.file;$("play").disabled=!t.file;
  $("confidence").textContent=t.analysis?("Tempo estimate: "+(t.analysis.confidence>=.4?"strong":t.analysis.confidence>=.2?"moderate":"weak")+" periodicity. Verify against playback; offset and BPM are editable."):"Chart imported; relink audio to analyze or regenerate.";
  $("seek").max=t.duration;renderSelection();draw();
}
function renderSelection(){
  const t=track(),n=t?.notes[selectedNote];$("apply-note").disabled=!n;$("delete-note").disabled=!n;
  $("selection").textContent=n?"Note "+(selectedNote+1)+" / "+t.notes.length:"No note selected";
  if(n){$("note-time").value=n.t;$("note-lane").value=n.lane;$("note-rpm").value=n.rpm;$("note-hold").value=n.hold??0;}
}
function noteFromFields(){
  for(const id of ["note-time","note-rpm","note-hold"])if($(id).value==="")throw Error("Complete all note fields.");
  return {t:C.round(Number($("note-time").value)),lane:Number($("note-lane").value),rpm:Number($("note-rpm").value),hold:C.round(Number($("note-hold").value))};
}
function replaceNotes(notes,focus=null){
  const t=track();notes.sort((a,b)=>a.t-b.t);C.validate({...serialize(t),notes});t.notes=notes;
  selectedNote=focus?notes.indexOf(focus):-1;renderEditor(false);renderList();status("Chart updated.","success");
}
function seek(t){
  const tr=track();if(!tr)return;
  cursor=C.clamp(t,0,tr.duration);if(tr.file&&Number.isFinite(audio.duration))audio.currentTime=Math.min(cursor,audio.duration);
  $("seek").value=cursor;draw();
}
function selectNote(i){
  const t=track();if(!t||!t.notes.length)return;
  selectedNote=C.clamp(i,0,t.notes.length-1);const n=t.notes[selectedNote];
  if(n.t<viewStart||n.t>viewStart+viewSpan)viewStart=Math.max(0,n.t-viewSpan*.25);
  seek(n.t);renderSelection();draw();
}
function draw(){
  const t=track();if(!t)return;
  const over=$("overview"),o=over.getContext("2d"),w=over.width,h=over.height;
  o.fillStyle="#0b111d";o.fillRect(0,0,w,h);
  if(t.analysis?.wave){o.fillStyle="#385b77";t.analysis.wave.forEach((v,i)=>{const width=w/t.analysis.wave.length;o.fillRect(i*width,h/2-v*h*.47,Math.max(1,width-1),v*h*.94);});}
  o.fillStyle="#58e4e724";o.fillRect(viewStart/t.duration*w,0,viewSpan/t.duration*w,h);o.strokeStyle="#58e4e7";o.strokeRect(viewStart/t.duration*w+.5,.5,Math.min(w,viewSpan/t.duration*w),h-1);
  o.fillStyle="#f5f7ff";o.fillRect(cursor/t.duration*w,0,2,h);
  const canvas=$("timeline"),ctx=canvas.getContext("2d"),W=canvas.width,H=canvas.height,L=70,top=25,laneH=(H-top-12)/5,ww=W-L-12;
  ctx.fillStyle="#0b111d";ctx.fillRect(0,0,W,H);
  ctx.font="12px system-ui";ctx.textBaseline="middle";
  const scale=ww/viewSpan,px=time=>L+(time-viewStart)*scale;
  for(let i=0;i<5;i++){
    const y=top+i*laneH;ctx.fillStyle=i%2?"#141c2b":"#101827";ctx.fillRect(L,y,ww,laneH-2);
    ctx.fillStyle=colors[i];ctx.fillText("LANE "+(5-i),9,y+laneH/2);
  }
  const tick=viewSpan>60?10:viewSpan>20?5:viewSpan>8?2:1;
  for(let s=Math.ceil(viewStart/tick)*tick;s<=viewStart+viewSpan;s+=tick){
    const x=px(s);ctx.strokeStyle="#2a3549";ctx.beginPath();ctx.moveTo(x,top);ctx.lineTo(x,H-10);ctx.stroke();ctx.fillStyle="#91a0ba";ctx.fillText(fmt(s),x+3,11);
  }
  if(t.bpm>0&&viewSpan<=30){const beat=60/t.bpm;ctx.strokeStyle="#223143";for(let bt=t.phase+Math.ceil((viewStart-t.phase)/beat)*beat;bt<viewStart+viewSpan;bt+=beat){ctx.beginPath();ctx.moveTo(px(bt),top);ctx.lineTo(px(bt),H-10);ctx.stroke();}}
  ctx.save();ctx.beginPath();ctx.rect(L,top,ww,H-top);ctx.clip();
  t.notes.forEach((n,i)=>{if(n.t+(n.hold||0)<viewStart||n.t>viewStart+viewSpan)return;
    const x=px(n.t),y=top+(4-n.lane)*laneH+laneH/2,hold=(n.hold||0)*scale;
    ctx.fillStyle=colors[4-n.lane];if(hold>0){ctx.globalAlpha=.38;ctx.fillRect(x,y-8,hold,16);ctx.globalAlpha=1;}
    ctx.fillRect(x-4,y-12,8,24);if(i===selectedNote){ctx.strokeStyle="#fff";ctx.lineWidth=2;ctx.strokeRect(x-7,y-16,14+hold,32);ctx.lineWidth=1;}
  });
  const x=px(cursor);ctx.strokeStyle="#f4f7ff";ctx.lineWidth=2;ctx.beginPath();ctx.moveTo(x,top);ctx.lineTo(x,H);ctx.stroke();ctx.restore();
  $("time").textContent=fmt(cursor)+" / "+fmt(t.duration);$("zoom-label").textContent=viewSpan+" s";
}
function updatePlayback(){
  if(track()?.file&&!audio.paused){
    cursor=audio.currentTime;
    if($("follow").checked&&(cursor<viewStart||cursor>viewStart+viewSpan*.88)) viewStart=Math.max(0,cursor-viewSpan*.2);
    $("seek").value=cursor;draw();
  }
  requestAnimationFrame(updatePlayback);
}
function zoom(f){const t=track();if(!t)return;viewSpan=C.clamp(Math.round(viewSpan*f),5,120);viewStart=Math.max(0,cursor-viewSpan*.2);draw();}
function metadataChanged(){
  const t=track();if(!t)return;
  const title=$("title").value.trim(),artist=$("artist").value.trim();if(!title){status("Title cannot be empty.","error");$("title").value=t.title;return;}t.title=title;t.artist=artist;renderList();renderEditor(false);
}
button("browse",()=>$("files").click());button("empty-import",()=>$("files").click());button("add-files",()=>$("files").click());button("folder",()=>$("folders").click());button("open-library",()=>$("json").click());
for(const id of ["files","folders"])$(id).onchange=e=>{importFiles(e.target.files);e.target.value="";};
$("json").onchange=e=>{importLibrary(e.target.files[0]);e.target.value="";};
const drop=$("drop");drop.ondragover=e=>{e.preventDefault();drop.classList.add("drag");};drop.ondragleave=()=>drop.classList.remove("drag");
async function walk(entry){
  if(entry.isFile)return [await new Promise((res,rej)=>entry.file(res,rej))];
  if(!entry.isDirectory)return [];
  const reader=entry.createReader(),files=[];while(true){const entries=await new Promise((res,rej)=>reader.readEntries(res,rej));if(!entries.length)break;for(const child of entries)files.push(...await walk(child));}return files;
}
drop.ondrop=async e=>{e.preventDefault();drop.classList.remove("drag");try{const items=[...e.dataTransfer.items].map(i=>i.webkitGetAsEntry?.()).filter(Boolean);const files=[...e.dataTransfer.files];if(items.length)importFiles((await Promise.all(items.map(walk))).flat());else importFiles(files);}catch(e){error(e);}};
drop.onkeydown=e=>{if(e.key==="Enter"||e.key===" "){e.preventDefault();$("files").click();}};
$("title").onchange=metadataChanged;$("artist").onchange=metadataChanged;
button("regen",()=>{
  const t=track();if(!t?.analysis)return;
  if(!confirm("Replace this song’s notes with a newly generated chart?"))return;
  const options={bpm:Number($("bpm").value),phase:Number($("phase").value),rpm:Number($("rpm").value),difficulty:$("difficulty").value};
  const notes=C.generate(t.duration,t.analysis,options);C.validate({...serialize(t),notes});
  Object.assign(t,options,{notes});selectedNote=-1;renderList();renderEditor(false);status("Generated "+notes.length+" "+t.difficulty+" notes.","success");
});
button("reanalyze",async()=>{
  const t=track();if(!t?.file||busy)return;busy=true;renderList();renderEditor(false);status("Analyzing "+t.title+"…");
  try{const r=await analyze(t.file);t.analysis=r.analysis;if(track()===t){$("bpm").value=t.analysis.bpm;$("phase").value=t.analysis.phase;$("rpm").value=C.clamp(Math.round(t.analysis.bpm/2),50,110);}status("Analysis ready. Choose Generate chart to replace notes.","success");}
  catch(e){error(e);}finally{busy=false;renderList();renderEditor(false);}
});
button("export",()=>download(tracks));button("export-track",()=>download([track()]));
button("play",()=>{if(!track()?.file)return;if(audio.paused)audio.play().catch(error);else audio.pause();});
audio.onplay=()=>$("play").textContent="Ⅱ Pause";audio.onpause=()=>$("play").textContent="▶ Play";audio.onended=()=>{cursor=track()?.duration||0;draw();};
audio.onerror=()=>{if(url)status("Browser could not play this audio file.","error");};
$("seek").oninput=e=>{seek(Number(e.target.value));viewStart=Math.max(0,cursor-viewSpan*.2);draw();};
$("overview").onclick=e=>{const rect=e.currentTarget.getBoundingClientRect();seek((e.clientX-rect.left)/rect.width*track().duration);viewStart=Math.max(0,cursor-viewSpan*.2);draw();};
$("timeline").onclick=e=>{
  const canvas=e.currentTarget,r=canvas.getBoundingClientRect(),x=(e.clientX-r.left)/r.width*canvas.width,y=(e.clientY-r.top)/r.height*canvas.height;
  if(x<70||x>canvas.width-12||y<25||y>canvas.height-12)return;
  const lane=4-Math.floor((y-25)/((canvas.height-25-12)/5)),time=viewStart+(x-70)/(canvas.width-82)*viewSpan;
  const t=track(),threshold=10/(canvas.width-82)*viewSpan;let idx=t.notes.findIndex(n=>n.lane===lane&&time>=n.t-threshold&&time<=n.t+(n.hold||0)+threshold);
  if(idx>=0){selectNote(idx);return;}
  selectedNote=-1;seek(time);renderSelection();$("note-time").value=C.round(Math.max(.5,cursor));$("note-lane").value=lane;$("note-rpm").value=t.rpm;$("note-hold").value=0;
};
button("add-note",()=>{const n=noteFromFields();replaceNotes([...track().notes,n],n);});
button("apply-note",()=>{if(selectedNote<0)return;const n=noteFromFields(),notes=[...track().notes];notes[selectedNote]=n;replaceNotes(notes,n);});
button("delete-note",()=>{if(selectedNote<0)return;replaceNotes(track().notes.filter((_,i)=>i!==selectedNote));});
button("prev-note",()=>selectNote(selectedNote<=0?0:selectedNote-1));button("next-note",()=>selectNote(selectedNote+1));
button("shift-all",()=>{const shift=Number($("shift").value);if(!Number.isFinite(shift))throw Error("Invalid shift.");replaceNotes(track().notes.map(n=>({...n,t:C.round(n.t+shift)})));});
button("zoom-in",()=>zoom(.5));button("zoom-out",()=>zoom(2));
window.addEventListener("beforeunload",e=>{if(tracks.length){e.preventDefault();e.returnValue="";}});
requestAnimationFrame(updatePlayback);
