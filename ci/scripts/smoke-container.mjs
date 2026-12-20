import assert from 'node:assert/strict';
let response;
for (let attempt=0; attempt<40; attempt++) { try { response=await fetch('http://127.0.0.1:8080/ready'); if(response.ok) break; } catch {} await new Promise(r=>setTimeout(r,500)); }
assert.ok(response?.ok, 'Container never became ready');
const info=await (await fetch('http://127.0.0.1:8080/api/info')).json(); assert.equal(info.app,'CloudCart');
const quote=await fetch('http://127.0.0.1:8080/api/quote',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({items:[{id:'lamp',quantity:1}]})});
assert.equal(quote.status,200); assert.equal((await quote.json()).total,159800);
console.log('Container HTTP smoke checks passed');
