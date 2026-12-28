const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function harness(){const data=new Map(),store={getSync:(k,d)=>data.get(k)??d,putSync:(k,v)=>data.set(k,v.slice()),flush:async()=>{}};const c={exports:{},console,require:()=>({preferences:{getPreferencesSync:()=>store}})};vm.runInNewContext(ts.transpileModule(fs.readFileSync(path.join(__dirname,'../src/main/ets/view/ContactSearchHistory.ets'),'utf8'),{compilerOptions:{target:9,module:1}}).outputText,c);return {H:c.exports.ContactSearchHistory,data}}
test('history rotates at ten, trims, moves duplicates to front and deletes without a confirmation dependency',()=>{
 const {H}=harness(),h=new H();h.restore({},'app','self','user');for(let n=0;n<11;n++)h.remember('id'+n)
 assert.deepEqual(Array.from(h.terms),['id10','id9','id8','id7','id6','id5','id4','id3','id2','id1'])
 h.remember(' ID5 ');assert.equal(h.terms.length,10);assert.equal(h.terms[0],'ID5');h.remove('ID5');assert.equal(h.terms.length,9)
 h.clear();assert.equal(h.terms.length,0)
})
test('history restores at most ten and isolates application, account, and user/group/contact scope',()=>{
 const {H,data}=harness(),h=new H();data.set(JSON.stringify(['app','self','user']),Array.from({length:30},(_,i)=>'id'+i));h.restore({},'app','self','user');assert.equal(h.terms.length,10)
 h.remember('selected');for(const keys of [['app','self','group'],['app','other','user'],['other-app','self','user']]){const other=new H();other.restore({},...keys);assert.equal(other.terms.length,0)}
 const restored=new H();restored.restore({},'app','self','user');assert.equal(restored.terms[0],'selected');assert.equal(restored.terms.length,10)
})
