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
  // Remove only pulses that would occupy the knob-turn interval. The first
  // scoring marker in the next lane stays on its original musical beat.
  function spaceTransitions(notes, seconds=2.5) {
    if(!Number.isFinite(seconds)||seconds<1.5||seconds>5)throw Error("Transition gap must be 1.5–5 seconds.");
    const spaced=[];
    for(const n of notes){
      while(spaced.length&&spaced.at(-1).lane!==n.lane
        &&n.t-(spaced.at(-1).t+(spaced.at(-1).hold??0))<seconds-1e-7)spaced.pop();
      spaced.push({...n});
    }
    return spaced;
  }
  function classifyEnergy(energy){
    const med=median(energy), flat=energy.every(x=>Math.abs(x-med)<1e-8);
    const cues=energy.map((activity,i)=>{
      const before=energy[Math.max(0,i-1)],after=energy[Math.min(energy.length-1,i+1)];
      return flat?"":(activity<med*.72?"recovery":
        (i>0&&activity>Math.max(med,before*1.28)?"drop":
          (after>Math.max(activity*1.18,med*.9)?"build":"")));
    });
    // A drop is a sustained high-energy section; extend into one adjacent
    // energetic phrase, and flag a neutral lead-in as a build.
    const initial=[...cues];
    for(let i=0;i<initial.length;i++){
      if(initial[i]!=="drop")continue;
      if(i>0&&cues[i-1]==="")cues[i-1]="build";
      if(i+1<cues.length&&cues[i+1]===""&&energy[i+1]>=med*.85)cues[i+1]="drop";
    }
    return cues;
  }
  // Add advisory energy cues to an existing chart without moving a single
  // beat timestamp or changing its authored cadence or resistance values.
  function annotate(track,analysis){
    const bpm=Number(track.bpm??analysis.bpm), offset=Number(track.beat_offset??analysis.phase??0);
    const span=16*60/bpm, first=offset+Math.floor((0-offset)/span)*span;
    const energy=[];
    for(let at=first;at<track.duration;at+=span){
      let e=0,n=0;
      for(let j=Math.max(0,Math.floor(at*analysis.hz));j<Math.min(analysis.energy.length,Math.ceil((at+span)*analysis.hz));j++){
        e+=.55*analysis.energy[j]+.3*analysis.bass[j]+.15*analysis.onset[j];n++;
      }
      energy.push(e/Math.max(1,n));
    }
    const cues=classifyEnergy(energy);
    return track.notes.map(n=>({...n,phase:cues[clamp(Math.floor((n.t-first)/span),0,cues.length-1)]||""}));
  }
  function generate(duration, analysis, settings={}) {
    const bpm=Number(settings.bpm??analysis.bpm), phase=Number(settings.phase??analysis.phase);
    const rpm=Number(settings.rpm??clamp(Math.round(bpm/2),50,110));
    const difficulty=settings.difficulty||"standard";
    if(!Number.isFinite(bpm)||bpm<40||bpm>240||!Number.isFinite(phase)||Math.abs(phase)>12||!Number.isFinite(rpm)||rpm<50||rpm>110)throw Error("BPM 40–240, offset ±12 s, cadence 50–110 RPM required.");
    const beat=60/bpm, baseStep=difficulty==="easy"?4:difficulty==="hard"?1:2;
    // Every other beat is the default. On exceptionally long tracks coarsen
    // the grid to fit the game's bounded chart size.
    const step=baseStep*Math.max(1,Math.ceil(duration/(beat*baseStep*7200)));
    const transition=2.5;
    // Leave enough space for at least two ordinary pulses before the
    // transition gap, with phrase boundaries aligned to musical bars.
    const alignment=step%4===0?step:step%2===0?step*2:step*4;
    const phrase=Math.ceil(Math.max(difficulty==="easy"?16:8,transition/beat+2*step)/alignment)*alignment;
    const span=phrase*beat;
    const starts=[];
    // Start on the selected beat grid after a brief lead-in; keep a tail for
    // the final hit judgement. Lane changes occur per phrase, not per pulse.
    const first=phase+Math.ceil((Math.min(2,duration*.22)-phase)/beat)*beat;
    for(let at=first;at<duration-.75;at+=span)starts.push(at);
    if(!starts.length)starts.push(.5);
    const avg=(v,start,end)=>{if(!v?.length)return 0;let sum=0,n=0;for(let i=Math.max(0,Math.floor(start*analysis.hz));i<Math.min(v.length,Math.ceil(end*analysis.hz));i++){sum+=v[i];n++;}return sum/Math.max(n,1);};
    const energy=starts.map(at=>.55*avg(analysis.energy,at,at+span)+.3*avg(analysis.bass,at,at+span)+.15*avg(analysis.onset,at,at+span));
    const sorted=[...energy].sort((a,b)=>a-b), med=median(energy);
    const flat=energy.every(x=>Math.abs(x-med)<1e-8);
    const cues=classifyEnergy(energy);
    const notes=[];let lane=2;
    for(let i=0;i<starts.length;i++){
      const at=starts[i],activity=energy[i];
      const cue=cues[i];
      let level=flat?2:clamp(Math.floor(5*sorted.filter(x=>x<activity).length/Math.max(1,sorted.length)),0,4);
      if(i===0||i===starts.length-1)level=Math.min(level,1);
      lane+=Math.sign(level-lane);
      for(let k=0;k<phrase;k+=step){
        const when=round(at+k*beat);
        if(when<.5||when>duration-.75||notes.length>=7200)continue;
        // Occasional short sustain between pulses rather than a long empty gap.
        const hold=(difficulty!=="hard"&&i%4===2&&k===step&&k+step<phrase&&activity<med)
          ?round(Math.min(step*beat*.7, duration-when-.25)):0;
        notes.push({t:when,lane,rpm,hold,phase:cue});
      }
    }
    if(!notes.length)notes.push({t:.5,lane:2,rpm,hold:0});
    return spaceTransitions(notes,transition);
  }
  function validate(track){
    if(typeof track.title!=="string"||!track.title.trim())throw Error("A title is required.");
    if(typeof track.artist!=="string")throw Error("Artist must be text.");
    if(!Number.isFinite(track.duration)||track.duration<4||track.duration>3600)throw Error("Track duration must be 4–3600 seconds.");
    if(typeof track.audio!=="string"||!/^[^/\\:]+\.(mp3|ogg|wav)$/i.test(track.audio))throw Error("Audio must be a local MP3, OGG or WAV filename.");
    if(!Array.isArray(track.notes)||!track.notes.length||track.notes.length>7200)throw Error("A chart requires 1–7200 notes.");
    let prev,laneSince=0;
    for(const [i,n] of track.notes.entries()){
      const h=n.hold??0;
      if(![n.t,n.lane,n.rpm,h].every(Number.isFinite)||n.t<.5||n.t>=track.duration||!Number.isInteger(n.lane)||n.lane<0||n.lane>4||n.rpm<50||n.rpm>110||h<0||h>12||n.t+h>track.duration)throw Error("Invalid note "+(i+1)+".");
      if(prev&&(n.t<=prev.t||n.t<prev.t+(prev.hold??0)))throw Error("Note "+(i+1)+": overlapping or unsorted notes.");
      if(!prev||n.lane!==prev.lane){
        if(prev&&n.t-laneSince<1.5)throw Error("Note "+(i+1)+": resistance lanes must last at least 1.5 seconds.");
        laneSince=n.t;
      }
      prev=n;
    }
    return true;
  }
  const api={analyze,generate,annotate,spaceTransitions,validate,round,clamp};
  if(typeof module!=="undefined")module.exports=api;else root.BeatCore=api;
})(typeof self!=="undefined"?self:globalThis);
