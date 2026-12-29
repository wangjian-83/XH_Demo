const BASE='http://127.0.0.1:8792';
const tokens=[];
for (let i=0;i<30;i++){
  const r=await fetch(BASE+'/login',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({code:`mock:authbusy-${i}`,clientVersion:'0.1.0'})});
  const j=await r.json(); if(!j.ok) throw new Error('login '+i+' '+JSON.stringify(j));
  tokens.push(j.token);
}
const codes={};
await Promise.all(tokens.map((tok,i)=>new Promise((resolve)=>{
  const ws=new WebSocket('ws://127.0.0.1:8792/ws');
  let seq=0;
  const send=(type,payload={},reqId='')=>{ ws.send(JSON.stringify({v:1,type,seq:++seq,reqId,payload})); };
  let welcomed=false;
  ws.addEventListener('open',()=>send('auth',{token:tok},'a'+i));
  ws.addEventListener('message',(ev)=>{ let m=null; try{m=JSON.parse(ev.data);}catch{} if(m&&m.type==='ws.welcome'){welcomed=true; ws.close(); resolve();} });
  ws.addEventListener('close',(ev)=>{ const k=ev.code+':'+(ev.reason||''); codes[k]=(codes[k]||0)+1; resolve(); });
  ws.addEventListener('error',()=>{});
  setTimeout(()=>{ if(!welcomed){ try{ws.close();}catch{} } resolve(); },15000);
})));
console.log(JSON.stringify({tokens:tokens.length, closeCodes:codes}));
