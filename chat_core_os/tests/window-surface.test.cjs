const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js');
const file=require('node:path').join(__dirname,'../src/main/ets/state/OsWindowSurface.ets');
function load(){const context={exports:{},$r:key=>({id:key}),ObservedV2:c=>c,Trace:()=>{}};vm.runInNewContext(ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:1,target:7,experimentalDecorators:true}}).outputText,context);return context.exports;}
test('late hidden callback cannot clear the newly displayed profile',()=>{const {OsWindowSurface,OsWindowSurfaceKind}=load();const s=OsWindowSurface.shared;s.show(1,OsWindowSurfaceKind.Profile);s.show(2,OsWindowSurfaceKind.Profile);s.hide(1);assert.equal(s.kind,OsWindowSurfaceKind.Profile);s.hide(2);assert.equal(s.kind,OsWindowSurfaceKind.Plain)});
test('media overlay and profile return keep one page owner',()=>{const {OsWindowSurface,OsWindowSurfaceKind}=load();const s=OsWindowSurface.shared;s.show(1,OsWindowSurfaceKind.Media);assert.equal(s.kind,OsWindowSurfaceKind.Media);s.show(1,OsWindowSurfaceKind.Profile);s.hide(1);assert.equal(s.kind,OsWindowSurfaceKind.Plain)});
test('logout reset discards any page surface',()=>{const {OsWindowSurface,OsWindowSurfaceKind}=load();const s=OsWindowSurface.shared;s.show(1,OsWindowSurfaceKind.Profile);s.reset();assert.equal(s.kind,OsWindowSurfaceKind.Plain);s.hide(1);assert.equal(s.kind,OsWindowSurfaceKind.Plain)});

test('settings backdrop follows the owning scroll offset and stays on its plain surface once the image has left',()=>{
 const {OsWindowSurface:S,OsWindowSurfaceKind:K}=load(),s=S.shared
 s.show(1,K.Profile,{id:'surface'},true,120)
 assert.equal(s.scrollingProfile,true);assert.equal(s.profileScrollOffset,120)
 assert.equal(typeof s.scrollProfile,'function')
 s.scrollProfile(1,250);assert.equal(s.profileScrollOffset,250)
 s.scrollProfile(1,900);assert.equal(s.profileScrollOffset,S.SETTINGS_BACKGROUND_HEIGHT)
 s.scrollProfile(1,-8);assert.equal(s.profileScrollOffset,0)
 s.scrollProfile(1,Number.NaN);assert.equal(s.profileScrollOffset,0)
})
test('late scrolling from a hidden profile cannot move the newly displayed backdrop',()=>{
 const {OsWindowSurface:S,OsWindowSurfaceKind:K}=load(),s=S.shared
 s.show(1,K.Profile,{id:'surface'},true,100)
 s.show(2,K.Profile,{id:'surface'},true,40)
 assert.equal(typeof s.scrollProfile,'function')
 s.scrollProfile(1,300);s.hide(1)
 assert.equal(s.profileScrollOffset,40);assert.equal(s.scrollingProfile,true)
 s.hide(2);assert.equal(s.profileScrollOffset,0);assert.equal(s.scrollingProfile,false)
})
test('returning to a static contact or a media overlay cannot inherit the settings scroll transform',()=>{
 const {OsWindowSurface:S,OsWindowSurfaceKind:K}=load(),s=S.shared
 s.show(1,K.Profile,{id:'surface'},true,200)
 s.show(1,K.Media);assert.equal(typeof s.scrollProfile,'function');s.scrollProfile(1,250)
 assert.equal(s.profileScrollOffset,0)
 s.show(2,K.Profile);assert.equal(s.scrollingProfile,false);assert.equal(s.profileScrollOffset,0)
})

test('bottom surface follows the current owner and late hidden callbacks cannot reset it',()=>{
 const {OsWindowSurface:S,OsWindowSurfaceKind:K}=load(),s=S.shared
 s.show(1,K.Plain,{id:'chat'},false,0,{id:'selection'})
 assert.equal(s.baseColor.id,'chat');assert.equal(s.bottomColor.id,'selection')
 s.show(2,K.Profile,{id:'profile'});s.hide(1)
 assert.equal(s.bottomColor.id,'profile')
 s.hide(2);assert.equal(s.bottomColor.id,'app.color.os_background')
})
