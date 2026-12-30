importScripts("core.js");
self.onmessage=({data})=>{
  try{
    const result=BeatCore.analyze(data.samples,data.rate);
    self.postMessage({result},[result.energy.buffer,result.bass.buffer,result.onset.buffer]);
  }catch(error){self.postMessage({error:String(error.message||error)});}
};
