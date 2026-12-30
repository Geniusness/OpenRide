/* BeatRide Studio — local analysis and chart generation. Apache-2.0. */
(function(root) {
  "use strict";
  const round = n => Math.round(n * 1000) / 1000;
  const clamp = (n,a,b) => Math.max(a,Math.min(b,n));
  const median = a => { const b = [...a].sort((a,b)=>a-b); return b[Math.floor(b.length/2)] || 0; };
  function analyze(samples, rate) {
    // 100 Hz multiband energy envelopes; no audio leaves the browser.
    const hop = Math.round(rate/100), hz = rate/hop, count = Math.floor(samples.length/hop);
    if (count < 400) throw Error("A track must be at least four seconds.");
    const energy = new Float32Array(count), bass = new Float32Array(count), onset = new Float32Array(count);
    const a=1-Math.exp(-2*Math.PI*150/rate), b=1-Math.exp(-2*Math.PI*1700/rate);
    let low=0, mid=0, prev=[0,0,0], maximum=0;
    for(let i=0;i<count;i++){
      let l=0,m=0,h=0,e=0;
      for(let j=0;j<hop;j++){
        const x=samples[i*hop+j]; low+=a*(x-low); mid+=b*(x-mid);
        l+=low*low; m+=(mid-low)**2; h+=(x-mid)**2; e+=x*x;
      }
      const bands=[l,m,h].map(v=>Math.log1p(600*Math.sqrt(v/hop)));
      onset[i]=Math.max(0,bands[0]-prev[0])*1.5+Math.max(0,bands[1]-prev[1])+Math.max(0,bands[2]-prev[2])*1.2;
      prev=bands; energy[i]=Math.sqrt(e/hop); bass[i]=Math.sqrt(l/hop); maximum=Math.max(maximum,energy[i]);
    }
    if(maximum < 0.0001) throw Error("No audible signal detected.");
    // Normalized autocorrelation. Detect a likely beat in dance-music range,
    // then refine on the full recording by measuring periodic onset coherence.
    const mean=onset.reduce((a,b)=>a+b,0)/count;
    const centered=Float32Array.from(onset,x=>x-mean);
    const ac=new Float64Array(Math.ceil(hz*1.3));
    for(let k=1;k<ac.length;k++){
      let dot=0,aa=0,bb=0;
      for(let i=k;i<count;i++){const x=centered[i],y=centered[i-k];dot+=x*y;aa+=x*x;bb+=y*y;}
      ac[k]=dot/Math.sqrt(aa*bb||1);
    }
    const candidates=[];
    for(let k=Math.ceil(hz*60/195);k<=Math.floor(hz*60/100);k++){
      if(ac[k]<ac[k-1]||ac[k]<ac[k+1])continue;
      const delta=clamp(.5*(ac[k-1]-ac[k+1])/(ac[k-1]-2*ac[k]+ac[k+1]||1),-.5,.5);
      candidates.push({bpm:60*hz/(k+delta),score:ac[k]+.35*(ac[2*k]||0)});
    }
    candidates.sort((a,b)=>b.score-a.score);
    const top=candidates[0]||{bpm:120,score:0};
    // Weighted beat phase via onset histogram. Refine within a narrow range,
    // maximizing concentration at beat subdivisions rather than rounding tempo.
    function coherence(bpm, harmonic=2){
      let re=0,im=0,weight=0;
      const step=2*Math.PI*bpm*harmonic/(60*hz);
      for(let i=0;i<count;i+=2){
        const w=onset[i]; re+=w*Math.cos(step*i);im+=w*Math.sin(step*i);weight+=w;
      }
      return Math.hypot(re,im)/Math.max(weight,1e-9);
    }
    let best=top.bpm,bestScore=-1;
    for(const c of candidates.slice(0,3)){
      for(let off=-2;off<=2.001;off+=.10){
        const bpm=c.bpm+off;if(bpm<100||bpm>195)continue;
        const value=(coherence(bpm,1)+coherence(bpm,2)+coherence(bpm,4)*.45)*.8+c.score*.35;
        if(value>bestScore){bestScore=value;best=bpm;}
      }
    }
    // Second pass fine enough for long songs; use a stable integer BPM when close.
    const center=best;
    for(let off=-.1;off<=.101;off+=.01){
      const bpm=center+off,v=coherence(bpm,1)+coherence(bpm,2)+coherence(bpm,4)*.45;
      const old=coherence(best,1)+coherence(best,2)+coherence(best,4)*.45;
      if(v>old)best=bpm;
    }
    if(Math.abs(best-Math.round(best))<.035)best=Math.round(best);
    const period=60/best, bins=new Float32Array(64);
    for(let i=0;i<count;i++)bins[Math.floor((i/hz/period%1)*64)]+=onset[i];
    let phaseBin=0, peak=-1;
    for(let i=0;i<64;i++){const v=bins[i]+.65*(bins[(i+63)%64]+bins[(i+1)%64]);if(v>peak){peak=v;phaseBin=i;}}
    const phase=(phaseBin+.5)*period/64;
    const wave=Array.from({length:640},(_,i)=>{
      let v=0;for(let j=Math.floor(i*count/640);j<Math.ceil((i+1)*count/640);j++)v=Math.max(v,energy[j]||0);
      return v/maximum;
    });
    return {bpm:round(best),phase:round(phase),confidence:clamp(top.score,0,1),hz,energy,bass,onset,wave};
  }
  function generate(duration, analysis, settings={}) {
    const bpm=Number(settings.bpm??analysis.bpm), phase=Number(settings.phase??analysis.phase);
    const rpm=Number(settings.rpm??clamp(Math.round(bpm/2),50,110));
    const difficulty=settings.difficulty||"standard";
    if(!Number.isFinite(bpm)||bpm<40||bpm>240||!Number.isFinite(phase)||Math.abs(phase)>12||!Number.isFinite(rpm)||rpm<50||rpm>110)throw Error("BPM 40–240, offset ±12 s, cadence 50–110 RPM required.");
    const beat=60/bpm, phrase=(difficulty==="easy"?24:difficulty==="hard"?8:16);
    const span=phrase*beat;
    // More frequent notes on energetic blocks, with gradual lane movement.
    const starts=[];
    for(let at=phase+Math.ceil((Math.min(4,duration*.22)-phase)/beat)*beat;at<duration-.55;at+=span)starts.push(at);
    if(!starts.length)starts.push(.5);
    const avg=(v,start,end)=>{if(!v?.length)return 0;let sum=0,n=0;for(let i=Math.max(0,Math.floor(start*analysis.hz));i<Math.min(v.length,Math.ceil(end*analysis.hz));i++){sum+=v[i];n++;}return sum/Math.max(n,1);};
    const energy=starts.map(at=>.55*avg(analysis.energy,at,at+span)+.3*avg(analysis.bass,at,at+span)+.15*avg(analysis.onset,at,at+span));
    const sorted=[...energy].sort((a,b)=>a-b);
    const med=median(energy), notes=[];let lane=2;
    for(let i=0;i<starts.length;i++){
      const at=starts[i],activity=energy[i];
      let level=energy.every(x=>Math.abs(x-med)<1e-8)?2:clamp(Math.floor(5*sorted.filter(x=>x<activity).length/Math.max(1,sorted.length)),0,4);
      if(i===0||i===starts.length-1)level=Math.min(level,1);
      lane+=Math.sign(level-lane);
      const step=difficulty==="easy"?8:difficulty==="hard"?2:4;
      const offsets=[0];for(let k=step;k<phrase;k+=step){
        // Preserve at least 1.5s before the next possible lane transition.
        if((phrase-k)*beat>=1.65&&(difficulty==="hard"||activity>=med||k%8===0))offsets.push(k);
      }
      for(let j=0;j<offsets.length;j++){
        const when=round(at+offsets[j]*beat);
        if(when<.5||when>=duration-.15)continue;
        const next=j+1<offsets.length?at+offsets[j+1]*beat:(starts[i+1]??duration);
        const previous=notes.at(-1);
        if(previous&&lane!==previous.lane&&when-previous.t<1.5)continue;
        const hold=j===offsets.length-1&&next-when>1.8?round(Math.min(beat*4,next-when-.25,12)):0;
        notes.push({t:when,lane,rpm,hold});
      }
    }
    if(!notes.length)notes.push({t:.5,lane:2,rpm,hold:0});
    return notes;
  }
  function validate(track){
    if(typeof track.title!=="string"||!track.title.trim())throw Error("A title is required.");
    if(typeof track.artist!=="string")throw Error("Artist must be text.");
    if(!Number.isFinite(track.duration)||track.duration<4||track.duration>3600)throw Error("Track duration must be 4–3600 seconds.");
    if(typeof track.audio!=="string"||!/^[^/\\:]+\.(mp3|ogg|wav)$/i.test(track.audio))throw Error("Audio must be a local MP3, OGG or WAV filename.");
    if(!Array.isArray(track.notes)||!track.notes.length||track.notes.length>7200)throw Error("A chart requires 1–7200 notes.");
    let prev;
    for(const [i,n] of track.notes.entries()){
      const h=n.hold??0;
      if(![n.t,n.lane,n.rpm,h].every(Number.isFinite)||n.t<.5||n.t>=track.duration||!Number.isInteger(n.lane)||n.lane<0||n.lane>4||n.rpm<50||n.rpm>110||h<0||h>12||n.t+h>track.duration)throw Error("Invalid note "+(i+1)+".");
      if(prev&&(n.t<=prev.t||n.t<prev.t+(prev.hold??0)||(n.lane!==prev.lane&&n.t-prev.t<1.5)))throw Error("Note "+(i+1)+": overlapping or unsorted notes, or lane change under 1.5 seconds.");
      prev=n;
    }
    return true;
  }
  const api={analyze,generate,validate,round,clamp};
  if(typeof module!=="undefined")module.exports=api;else root.BeatCore=api;
})(typeof self!=="undefined"?self:globalThis);
