const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const {deferred,settle}=require('./state-harness.cjs')
function harness(){
 const source=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/CreateTeamPage.ets'),'utf8'),a=source.indexOf('  private async pickAvatar()');assert.ok(a>=0,'creation opens the native picker directly')
 const code=source.slice(a,source.indexOf('  @Builder',a));let account='self';const pick=deferred(),upload=deferred(),calls=[]
 const globals={exports:{},ChatCore:{sdk:{loginService:{getLoginUser:()=>account}}},pickTeamAvatarPhoto:()=>pick.promise,uploadTeamAvatarUri:async(...args)=>{calls.push(['upload',...args.slice(0,3)]);return upload.promise},promptAction:{showToast:()=>calls.push(['toast'])},$r:x=>x}
 const fields=`activePage=true;submitting=false;avatarBusy=false;avatarPickerOpen=false;avatarGeneration=0;groupAvatar='https://old';groupAvatarPreview='';state={currentAccountId:'self'};getUIContext(){return {getHostContext:()=>({cacheDir:'/cache'})}};`
 vm.runInNewContext(ts.transpileModule(`export class Page{${fields}${code}}`,{compilerOptions:{module:1,target:9}}).outputText,globals)
 return {page:new globals.exports.Page(),pick,upload,calls,setAccount:v=>account=v}
}
test('creation previews the selected local URI before upload finishes and keeps SDK parameters remote-only',async()=>{const h=harness(),job=h.page.pickAvatar();h.pick.resolve('photo://chosen');await settle();assert.equal(h.page.groupAvatarPreview,'photo://chosen');assert.equal(h.page.groupAvatar,'https://old');assert.equal(h.page.avatarBusy,true);assert.equal(h.calls.length,1);h.upload.resolve('https://new');await job;assert.equal(h.page.groupAvatar,'https://new');assert.equal(h.page.avatarBusy,false)})
test('cancelling the system picker keeps the optional avatar unchanged',async()=>{const h=harness(),job=h.page.pickAvatar();h.pick.resolve('');await job;assert.equal(h.page.groupAvatar,'https://old');assert.equal(h.page.groupAvatarPreview,'');assert.equal(h.calls.length,0)})
test('failed upload restores the previous avatar and allows selecting again',async()=>{const h=harness(),job=h.page.pickAvatar();h.pick.resolve('photo://chosen');await settle();h.upload.reject(Error('network'));await job;assert.equal(h.page.groupAvatar,'https://old');assert.equal(h.page.groupAvatarPreview,'');assert.equal(h.page.avatarBusy,false);assert.ok(h.calls.some(c=>c[0]=='toast'))})
test('an old account or departed page cannot apply a pending avatar URL',async()=>{for(const change of [h=>h.setAccount('other'),h=>h.page.activePage=false]){const h=harness(),job=h.page.pickAvatar();h.pick.resolve('photo://chosen');await settle();change(h);h.upload.resolve('https://late');await job;assert.equal(h.page.groupAvatar,'https://old')}})
