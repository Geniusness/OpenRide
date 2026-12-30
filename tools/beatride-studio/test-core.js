/* Run with node test-core.js. Synthetic percussion pulses, no external music. */
const assert=require("node:assert/strict"),core=require("./core.js");
for (const bpm of [124,132,172,174]){
  const rate=11025,duration=45,samples=new Float32Array(rate*duration);
  for(let at=.12;at<duration;at+=60/bpm){
    const start=Math.round(at*rate);
    for(let i=0;i<rate*.06&&start+i<samples.length;i++)samples[start+i]=Math.sin(i/rate*Math.PI*2*90)*Math.exp(-i/(rate*.012))*.7;
  }
  const a=core.analyze(samples,rate);
  assert(Math.abs(a.bpm-bpm)<.5,`Expected ${bpm}, got ${a.bpm}`);
  const results=["easy","standard","hard"].map(difficulty=>{
    const notes=core.generate(duration,a,{difficulty});
    core.validate({title:"Synthetic pulse",artist:"",audio:"pulse.wav",duration,notes});
    return notes.length;
  });
  assert(results[0]<results[1]&&results[1]<results[2],results);
  assert(results[1]>=Math.floor((duration-4)*bpm/120),results);
}
const valid={title:"Test",artist:"",audio:"test.wav",duration:10,notes:[{t:1,lane:1,rpm:80},{t:3,lane:2,rpm:80}]};
assert(core.validate(valid));
assert(core.validate({...valid,notes:[{t:1,lane:1,rpm:80},{t:1.5,lane:1,rpm:80},{t:2,lane:1,rpm:80},{t:2.5,lane:2,rpm:80}]}));
for(const changed of [{...valid,audio:"../test.wav"},{...valid,notes:[{t:1,lane:1,rpm:80},{t:2,lane:2,rpm:80}]},{...valid,notes:[{t:1,lane:1,rpm:80,hold:4},{t:3,lane:1,rpm:80}]}])assert.throws(()=>core.validate(changed));
assert.throws(()=>core.analyze(new Float32Array(11025*5),11025));
console.log("Studio core tests passed");
