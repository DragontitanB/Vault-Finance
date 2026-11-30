// Dependency-free structural/script checks and an OFFLINE synthetic response fixture.
// No HTTP client, database connection, package install or TLS modification.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const collection = JSON.parse(fs.readFileSync(path.join(root, 'backend/postman/VaultFinance.Development.postman_collection.json'), 'utf8'));
const environment = JSON.parse(fs.readFileSync(path.join(root, 'backend/postman/VaultFinance.Local.postman_environment.json'), 'utf8'));
const launch = JSON.parse(fs.readFileSync(path.join(root, 'backend/src/VaultFinance.Api/Properties/launchSettings.json'), 'utf8'));
const origin = launch.profiles.https.applicationUrl.split(';').find(x => x.startsWith('https://'));
assert.equal(origin, 'https://localhost:7143');
assert.equal(collection.info.schema, 'https://schema.getpostman.com/json/collection/v2.1.0/collection.json');
assert.equal(collection.auth.type, 'noauth');
assert.equal(collection.protocolProfileBehavior.disableCookies, false);
assert.equal(collection.protocolProfileBehavior.followRedirects, false);
assert.equal(environment._postman_variable_scope, 'environment');
assert.equal(collection.item.length, 28);
const initial = new Map(environment.values.map(v => [v.key, v.value]));
assert.equal(initial.size, environment.values.length);
assert.equal(initial.get('baseUrl'), origin);
assert.equal(initial.get('developmentPromotionApproved'), 'false');
for (const v of environment.values) {
  assert.equal(v.enabled, true);
  if (!['baseUrl','developmentPromotionApproved','sessionHalted'].includes(v.key)) assert.equal(v.value, '', `Populated exported variable: ${v.key}`);
}
for (const key of ['demoPassword','csrfToken']) assert.equal(environment.values.find(v => v.key === key).type, 'secret');

const routes = new Set(['GET /health']);
for (const [file,prefix] of [['FinancialEndpoints.cs','/api/v1'],['AccountEndpoints.cs','/api/v1/accounts'],['AuthenticationEndpoints.cs','/api/v1/auth']]) {
  const source = fs.readFileSync(path.join(root,'backend/src/VaultFinance.Api/Endpoints',file),'utf8');
  for (const m of source.matchAll(/(?:group|endpoints)\.Map(Post|Get|Patch)\("([^"]*)"/g))
    routes.add(m[1].toUpperCase()+' '+prefix+m[2].replaceAll('{id:guid}','{id}'));
}
let scriptCount = 0;
function scripts(events = []) {
  for (const event of events) {
    assert.ok(['prerequest','test'].includes(event.listen)); assert.equal(event.script.type,'text/javascript');
    assert.ok(event.script.exec.every(line => typeof line === 'string'));
    const text = event.script.exec.join('\n');
    assert.ok(!/pm\.(sendRequest|execution\.runRequest)|console\.(log|info)/.test(text), 'Unexpected background request/logging');
    new vm.Script(text); scriptCount++;
  }
}
scripts(collection.event);
for (const item of collection.item) {
  assert.ok(item.name && item.request && Array.isArray(item.event));
  const request = item.request;
  assert.ok(request.url.startsWith('{{baseUrl}}/'));
  const target = request.url.slice('{{baseUrl}}'.length).replace(/\{\{[^}]+}}/g,'{id}');
  assert.ok(routes.has(request.method+' '+target), 'Route differs from API: '+request.url);
  assert.ok(!request.header.some(h => /^(cookie|authorization|ownerId|x-owner-id)$/i.test(h.key)));
  if (request.body) { assert.equal(request.body.mode,'raw'); assert.equal(request.body.options.raw.language,'json'); }
  scripts(item.event);
}

function fixture(approved, overrides = new Map()) {
  const values = new Map(initial); values.set('developmentPromotionApproved', String(approved));
  // Fixture-only value, never exported or logged. Real operators enter a local synthetic password.
  values.set('demoPassword','Offline-"synthetic"-\\only-000!');
  let sequence = 0;
  function replace(text) {
    return text.replace(/\{\{([^}]+)}}/g, (_, key) => key === '$guid'
      ? '00000000-0000-4000-8000-'+String(++sequence).padStart(12,'0') : String(overrides.get(key) ?? values.get(key) ?? ''));
  }
  const pm = {
    environment: { get:k=>values.get(k), set:(k,v)=>values.set(k,v), unset:k=>values.delete(k) },
    variables:{replaceIn:replace}, info:{}, execution:{
      setNextRequest:()=>{}, skipRequest:()=>{pm.skipped=true;}
    },
    expect(actual) { return {to:{eql(expected){ assert.deepEqual(JSON.parse(JSON.stringify(actual)),JSON.parse(JSON.stringify(expected))); }}}; },
    test(_name,run){try {run();} catch (error) {pm.testFailure=error;}}
  };
  function run(events,listen) {
    for (const e of (events??[]).filter(e=>e.listen===listen))
      new vm.Script(e.script.exec.join('\n')).runInNewContext({pm}, {timeout:1000});
  }
  function prepare(item) {
    pm.skipped=false; pm.info.requestName=item.name;
    const headers=new Map(item.request.header.map(h=>[h.key,h.value]));
    pm.request={method:item.request.method,url:{toString:()=>replace(item.request.url)},headers:{upsert:h=>headers.set(h.key,h.value)},body:{raw:item.request.body?.raw??'',update:v=>{pm.request.body.raw=v;}}};
    run(collection.event,'prerequest'); run(item.event,'prerequest');
    return {url:replace(item.request.url), headers, body:pm.request.body.raw ? JSON.parse(replace(pm.request.body.raw)) : null};
  }
  function respond(item,code,body) { pm.response={code,json:()=>body}; run(item.event,'test'); }
  return {pm,values,prepare,respond};
}
const denied=fixture(false);
assert.throws(()=>denied.prepare(collection.item[1]),/approval/i); assert.equal(denied.pm.skipped,true);
const wrongOrigin=fixture(true); wrongOrigin.values.set('baseUrl','https://example.invalid');
assert.throws(()=>wrongOrigin.prepare(collection.item[0]),/localhost/); assert.equal(wrongOrigin.pm.skipped,true);
const overriddenOrigin=fixture(true,new Map([['baseUrl','https://example.invalid']]));
assert.throws(()=>overriddenOrigin.prepare(collection.item[0]),/Resolved request origin/); assert.equal(overriddenOrigin.pm.skipped,true);

const f=fixture(true); let main=0n,savings=0n,opening=0n; let transferReceipt,transferKey;
const mainId='11111111-1111-4111-8111-111111111111',savingsId='22222222-2222-4222-8222-222222222222';
const owner='33333333-3333-4333-8333-333333333333';
const cents=s=>{ assert.equal(typeof s,'string'); assert.match(s,/^\d+\.\d{2}$/); return BigInt(s.replace('.','')); };
const money=c=>`${c/100n}.${String(c%100n).padStart(2,'0')}`;
for (let index=0;index<collection.item.length;index++) {
  const item=collection.item[index], request=f.prepare(item);
  let code=200,body={}; const id='44444444-4444-4444-8444-'+String(index).padStart(12,'0');
  if (request.body && 'amount' in request.body) cents(request.body.amount);
  if (item.request.method==='POST') assert.ok(request.headers.get('X-CSRF-TOKEN'));
  switch(index) {
    case 0: body={status:'ok'};break;
    case 1: case 4: body={token:'fixture-csrf-'+index};break;
    case 2: code=201; body={id:owner,email:f.values.get('demoEmail')};break;
    case 3: case 5: body={id:owner,email:f.values.get('demoEmail')};break;
    case 6: case 7: code=201; body={id:index===6?mainId:savingsId,currency:'DOP'};break;
    case 8: opening=main=cents(request.body.amount); body={openingAmount:money(opening),revision:1};break;
    case 9: savings=cents(request.body.amount);body={openingAmount:money(savings),revision:1,operationId:null};break;
    case 10: main+=cents(request.body.amount);body={amount:request.body.amount,kind:2,operationId:id};break;
    case 11: main-=cents(request.body.amount);body={amount:request.body.amount,kind:3,operationId:id};break;
    case 12:
      main-=cents(request.body.amount); savings+=cents(request.body.amount);
      body={amount:request.body.amount,kind:4,operationId:id};transferReceipt=body;transferKey=request.headers.get('Idempotency-Key');break;
    case 13: case 16: case 20: case 23: body={isInitialized:true,currency:'DOP',amount:money(main)};break;
    case 14: case 17: case 21: case 24: body={isInitialized:true,currency:'DOP',amount:money(savings)};break;
    case 15:
      assert.equal(request.headers.get('Idempotency-Key'),transferKey);
      assert.equal(f.pm.request.body.raw,f.values.get('transferKeyPayload'));
      body=transferReceipt;break;
    case 18: assert.ok(cents(request.body.amount)>main);code=422;body={code:'funds.insufficient'};break;
    case 19: main+=300000n;savings-=300000n;body={amount:'3000.00',kind:5,originalOperationId:f.values.get('transferOperationId'),operationId:id};break;
    case 22:
      assert.equal(request.body.expectedRevision,1); main=main-opening+cents(request.body.amount);opening=cents(request.body.amount);
      body={previousOpeningAmount:'10000.00',openingAmount:money(opening),previousRevision:1,revision:2};break;
    case 25: code=204;break;
    case 26: case 27: code=401;body={code:'authentication_required'};break;
    default: assert.fail('Unhandled fixture request');
  }
  f.respond(item,code,body);
}
assert.equal(main,1450000n); assert.equal(savings,0n); assert.equal(f.values.get('openingRevision'),2);
// Supplemental fixtures simulate a later authenticated CSRF refresh; the demo itself logged out.
f.values.set('csrfToken','fixture-only-refreshed-context');
const replay=f.prepare(collection.item[15]); assert.equal(replay.headers.get('Idempotency-Key'),transferKey);
const replayCorrection=f.prepare(collection.item[22]); assert.equal(replayCorrection.body.expectedRevision,1,'Retry must retain historical revision, not current revision 2');
const recoveryKey=f.values.get('correctionKey'),recoveryBody=f.values.get('correctionKeyPayload');
assert.throws(()=>f.respond(collection.item[22],503,{code:'financial.commit_outcome_unknown'}),/Unexpected/);
assert.equal(f.values.get('sessionHalted'),'true');
assert.throws(()=>f.prepare(collection.item[0]),/Resolve halted/);
assert.equal(f.values.get('correctionKey'),recoveryKey);assert.equal(f.values.get('correctionKeyPayload'),recoveryBody);
console.log(`Validated JSON structure, ${collection.item.length} routes, ${scriptCount} script syntax units, clean environment, approval/host guards, exact synthetic scenario and stable replay/recovery. No HTTP/SQL executed. This is not a full external JSON Schema engine or a Postman Desktop import run.`);
