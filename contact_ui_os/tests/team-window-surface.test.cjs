const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function harness(){
 const source=fs.readFileSync(path.join(__dirname,'../src/main/ets/pages/TeamPages.ets'),'utf8')
 const start=source.indexOf('  updateWindowSurface(): void')
 const method=source.slice(start,source.indexOf('  private back(): void',start))
 const calls=[],context={exports:{},$r:key=>({id:key}),calls,OsWindowSurface:{shared:{show:(_owner,kind)=>calls.push(kind)}},OsWindowSurfaceKind:{Profile:'profile',Media:'media',MediaEditor:'media_editor'}}
 const body=`export class Page { activePage=true;kind='info';showAvatar=true;avatarEditing=false;surfaceId=1;${method}}`
 vm.runInNewContext(ts.transpileModule(body,{compilerOptions:{module:1,target:7}}).outputText,context)
 return {page:new context.exports.Page(),calls}
}
test('repeated shown recomputation preserves the avatar editor surface',()=>{
 const {page,calls}=harness();page.avatarEditing=true;page.updateWindowSurface();page.updateWindowSurface()
 assert.deepEqual(calls,['media_editor','media_editor'])
})
test('cancel returns to media and closing returns to the profile surface',()=>{
 const {page,calls}=harness();page.avatarEditing=false;page.updateWindowSurface();page.showAvatar=false;page.updateWindowSurface()
 assert.deepEqual(calls,['media','profile'])
})
test('a hidden group page cannot overwrite the current window surface',()=>{
 const {page,calls}=harness();page.activePage=false;page.avatarEditing=true;page.updateWindowSurface();assert.deepEqual(calls,[])
})
