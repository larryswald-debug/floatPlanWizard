const { test } = require('@playwright/test');

const base = process.env.FPW_GPS02_BASE;
const trip = Number(process.env.FPW_GPS02_TRIP);
test.skip(!base || process.env.FPW_GPS02_ISOLATED !== 'true', 'Requires a disposable isolated GPS-02 captain and trip.');

async function shot(page, panel, path, width) {
  await page.setViewportSize({width, height:1450});
  await panel.evaluate(el => window.scrollTo(0, Math.max(0, scrollY + el.getBoundingClientRect().top - 260)));
  await page.waitForFunction(() => {
    const el=document.querySelector('#fpwV2ActionPanel');
    const r=el.getBoundingClientRect();
    const top=document.elementFromPoint(r.left+r.width/2, r.top+12);
    return el.contains(top);
  }, undefined, {timeout:7000});
  await panel.screenshot({path});
}

async function verifyPreferences(page, base, shot) {
  const panel = page.locator('#fpwV2ActionPanel'), toggle = panel.getByRole('switch');
  const state = panel.locator('#acGpsState');
  const status = async text => page.waitForFunction(t => document.querySelector('#acGpsState')?.textContent.includes(t), text);
  await status('Choosing a check-in');
  const initial = await toggle.getAttribute('aria-checked');
  if (initial !== 'true') throw Error('Expected a new trip with sharing On.');
  await shot('unconfirmed');
  let unblock;
  const hold = new Promise(r => { unblock = r; });
  const prefRoute = /tripGpsSharing\.cfc.*action=setPreference/i;
  await page.route(prefRoute, async route => { await hold; await route.continue(); }, {times:1});
  await toggle.focus(); await toggle.press('Space'); await status('Waiting for FPW');
  const pending = await toggle.getAttribute('aria-checked');
  await shot('preference-pending'); unblock(); await status('GPS sharing is off');
  await shot('off'); await page.reload({waitUntil:'domcontentloaded'}); await status('GPS sharing is off');
  if (await toggle.getAttribute('aria-checked') !== 'false') throw Error('Off did not persist.');
  await page.route(prefRoute, route => route.abort(), {times:1});
  await toggle.press('Enter'); await status('has not confirmed'); await shot('preference-error');
  if(await toggle.getAttribute('aria-checked')!=='false') throw Error('An unacknowledged On was displayed.');
  await panel.locator('[data-gps-retry]').click(); await status('Choosing a check-in'); await shot('on');
  const unavailable = /tripGpsSharing\.cfc.*action=getState/i;
  await page.route(unavailable,route=>route.abort()); await page.reload({waitUntil:'domcontentloaded'});
  await status('currently unavailable'); await shot('state-unavailable'); await page.unroute(unavailable);
  await panel.locator('[data-gps-retry]').click();await status('Choosing a check-in');
  return {initial, duringOffRequest:pending, acknowledgedOffPersisted:true, failedOnRetainedOff:true, readRecovered:true};
}

async function verifyLostResponse(page, base, shot) {
  const panel=page.locator('#fpwV2ActionPanel'), status=panel.locator('#acGpsState');
  await page.waitForFunction(()=>document.querySelector('#acGpsState')?.textContent.includes('Choosing'));
  const context=page.context(), origin=new URL(base).origin;
  await context.grantPermissions(['geolocation'], {origin});
  await page.route(/tripGpsSharing\.cfc.*action=confirmPublication/i, async route=>{
    const approved=await route.fetch();
    await context.setGeolocation({latitude:36.82,longitude:-75.96,accuracy:18});
    await route.fulfill({response:approved});
  },{times:1});
  const endpoint=/floatplan\.cfc.*action=checkin/i;
  const attempts=[];let committed;
  await page.route(endpoint,async route=>{
    const request=route.request().postDataJSON();attempts.push(request);
    const response=await route.fetch(); committed=await response.json();await route.abort();
  },{times:1});
  await panel.getByRole('button',{name:/On Track/}).dblclick({force:true});
  await page.waitForFunction(()=>document.querySelector('#fpwV2ActionFeedback')?.textContent.includes('not yet been confirmed'));
  if (!committed || !(committed.SUCCESS || committed.success) || committed.gpsDisposition!=='ACCEPTED') throw Error('Lost-response test did not reach a committed shared GPS check-in: '+JSON.stringify(committed));
  await shot('delivery-unconfirmed');
  const protectedPending=await page.evaluate(()=>{
    const key=Object.keys(sessionStorage).find(k=>k.startsWith('fpw.web.checkin.'));
    const raw=key?sessionStorage.getItem(key):'';
    return Boolean(raw && JSON.parse(raw).sealed && !raw.includes('latitude') && !raw.includes('publicationIntent'));
  });
  await page.reload({waitUntil:'domcontentloaded'});
  const next=page.waitForResponse(endpoint);
  await panel.locator('[data-gps-retry]').click();
  const replay=await next;const replayRequest=replay.request().postDataJSON();
  const replayBody=await replay.json();
  if (JSON.stringify(attempts[0])!==JSON.stringify(replayRequest) ||
      Object.keys(committed).some(k=>committed[k]!==replayBody[k])) throw Error('Retry changed the original submission or acknowledgement.');
  await page.waitForFunction(()=>document.querySelector('#acGpsState')?.textContent.includes('sharing is active'));
  await shot('active');
  return {firstCommitted:true,replayMatched:true,sameId:attempts[0].webSubmissionId===replayRequest.webSubmissionId,
    captured:true,sealedDuringUncertainty:protectedPending,acknowledged:replayBody.SUCCESS || replayBody.success,
    tabRecordCleared:await page.evaluate(()=>!Object.keys(sessionStorage).some(k=>k.startsWith('fpw.web.checkin.')))};
}

async function verifyAcquisitionFailures(page, base, shot) {
  const outcomes=[];
  for(const mode of ['denied','timeout','cancel']) {
    await page.evaluate(value=>{
      window.gps02Observed=[];
      Object.defineProperty(navigator.geolocation,'getCurrentPosition',{configurable:true,value:(ok,fail,opts)=>{
        window.gps02Observed.push(opts.maximumAge);
        if(value!=='cancel') fail({code:value==='denied'?1:3});
      }});
    },mode);
    await page.waitForFunction(()=>document.querySelector('#acGpsState')?.textContent.includes('Choosing'));
    const submission=page.waitForResponse(r=>r.url().includes('floatplan.cfc') && r.url().includes('action=checkin') && r.request().method()==='POST');
    await page.locator('#fpwV2ActionPanel').getByRole('button',{name:/On Track/}).click();
    if(mode==='cancel')await page.locator('[data-gps-no-fix]').click();
    const ack=await submission, body=ack.request().postDataJSON(), result=await ack.json();
    if(!(result.SUCCESS || result.success) || body.location || body.publicationIntent)throw Error('GPS-free check-in was not safely acknowledged: '+mode);
    await page.waitForFunction(()=>document.querySelector('#fpwV2ActionFeedback')?.textContent==='Check-in recorded.');
    outcomes.push({mode,accepted:true,sentLocation:false});
  }
  return outcomes;
}
async function verifyPreferenceRace(page, base, shot) {
  const panel=page.locator('#fpwV2ActionPanel'), box=panel.locator('[data-ac-gps-sharing]');
  await page.waitForFunction(()=>document.querySelector('#acGpsState')?.textContent.includes('Choosing'));
  const id=Number(await box.getAttribute('data-trip'));
  const other=await page.context().browser().newContext({storageState:await page.context().storageState()});
  let captures=0;
  try {
    const token=(await (await other.request.get(base+'/api/v1/auth.cfc?method=bootstrap')).json()).CSRF_TOKEN;
    async function choose(enabled) {
      const url=base+'/api/v1/tripGpsSharing.cfc?method=handle&action=';
      const state=await (await other.request.get(url+'getState&floatPlanId='+id)).json();
      const op=await page.evaluate(()=>crypto.randomUUID());
      const resp=await (await other.request.post(url+'setPreference',{headers:{'X-CSRF-Token':token},
        data:{floatPlanId:id,expectedRevision:state.revision,operationId:op,enabled}})).json();
      if(resp.enabled!==enabled)throw Error('Second browser preference did not commit.');
    }
    await page.exposeFunction('gps02CaptureStarted',()=>{captures++;});
    await page.evaluate(()=>{Object.defineProperty(navigator.geolocation,'getCurrentPosition',{configurable:true,value:ok=>{
      window.gps02Resume=()=>ok({timestamp:Date.now(),coords:{latitude:36.8,longitude:-75.9,accuracy:12}});window.gps02CaptureStarted();
    }});});
    await panel.getByRole('button',{name:/On Track/}).click();
    await page.waitForFunction(()=>typeof window.gps02Resume==='function');
    await choose(false);await choose(true);
    const response=page.waitForResponse(r=>r.url().includes('floatplan.cfc') && r.url().includes('action=checkin'));
    await page.evaluate(()=>window.gps02Resume());const invalid=await (await response).json();
    if(invalid.recorded!==false || invalid.ERROR!=='STALE_PREFERENCE_REVISION')throw Error('Stale capture unexpectedly accepted: '+invalid.ERROR);
    await page.waitForFunction(()=>!document.querySelector('[data-gps-private]')?.hidden);
    await shot('stale-gps-safe-checkin');
    await page.evaluate(()=>Object.defineProperty(navigator.geolocation,'getCurrentPosition',{configurable:true,value:(ok,fail)=>fail({code:1})}));
    const safe=page.waitForResponse(r=>r.url().includes('floatplan.cfc')&&r.url().includes('action=checkin'));
    await panel.locator('[data-gps-private]').click();const ack=await safe;
    const b=ack.request().postDataJSON(),result=await ack.json();
    if(!(result.success || result.SUCCESS) || b.location || b.publicationIntent)throw Error('Explicit private recovery failed.');
    return {captures,delayedFixRejected:invalid.ERROR,explicitPrivateCheckin:true};
  } finally {await other.close();}
}

test('Active Cruise sharing, interrupted delivery, failed GPS and changed consent', async ({page}, testInfo) => {
  test.setTimeout(240000);
  if (!['localhost','127.0.0.1'].includes(new URL(base).hostname) || !trip) throw Error('Expected a disposable loopback trip.');
  const ctx=page.context();
  await ctx.route('**/*',r=>new URL(r.request().url()).origin===new URL(base).origin ? r.continue() : r.abort());
  const boot=await (await ctx.request.get(base+'/api/v1/auth.cfc?method=bootstrap')).json();
  const auth=await (await ctx.request.post(base+'/api/v1/auth.cfc?method=handle',{data:{
    action:'login',email:process.env.FPW_GPS02_EMAIL,password:process.env.FPW_GPS02_PASSWORD,csrfToken:boot.CSRF_TOKEN}})).json();
  if(!auth.AUTH)throw Error('Disposable captain sign-in failed.');
  const preflight=await (await ctx.request.get(base+'/api/v1/tripGpsSharing.cfc?method=handle&action=getState&floatPlanId='+trip)).json();
  if (!preflight.publicationAvailable || preflight.revision !== 0) throw Error('This test requires a new, publication-enabled isolated trip.');
  await page.goto(base+'/app/active-cruise.cfm?floatPlanId='+trip);
  const panel=page.locator('#fpwV2ActionPanel');
  const capture=name=>shot(page,panel,testInfo.outputPath(name+'.png'),390);
  await test.step('Preference acknowledgement and failures',()=>verifyPreferences(page,base,capture));
  await test.step('Lost response, refresh and double-click',()=>verifyLostResponse(page,base,capture));
  await test.step('Permission denied, timeout and cancel',()=>verifyAcquisitionFailures(page,base,capture));
  await test.step('Changed consent during acquisition',()=>verifyPreferenceRace(page,base,capture));
});
