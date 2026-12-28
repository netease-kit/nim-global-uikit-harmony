const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
const source=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/ChatComposer.ets'),'utf8')
function method(name){const start=source.indexOf('  private '+name+'(');assert.ok(start>=0);let end=source.indexOf('{',start)+1,depth=1;while(depth){if(source[end]==='{')depth++;if(source[end]==='}')depth--;end++}return source.slice(start,end).replace('private ','')}
function setup(allowed){const calls=[],c={exports:{},Curve:{EaseOut:0},ComposerPanel:{None:0,Attachments:1,Emoji:2},calls};vm.runInNewContext(ts.transpileModule('export class Composer { '+['togglePanel','resumeEditing','record','submit','enforceInputGate'].map(method).join('\n')+' }',{compilerOptions:{target:9,module:1}}).outputText,c);const p=new c.exports.Composer();p.session={inputAllowed:allowed,panel:0,recordingHeld:false,recording:false};p.controller={stopEditing:()=>calls.push('stopEditing'),caretPosition:()=>calls.push('caret')};p.inputId='input';p.onPanelChange=panel=>{p.session.panel=panel};p.state={sdkReady:true,startRecording:async()=>calls.push('record'),finishRecording:async()=>calls.push('cancelRecord'),sendText:async()=>{calls.push('send');return false}};p.getUIContext=()=>({animateTo:(_,fn)=>fn(),getFocusController:()=>({requestFocus:()=>calls.push('focus')})});return {p,calls}}
test('a blocked group cannot open panels, focus the editor, start recording or submit through stale callbacks',async()=>{
 for(const action of [p=>p.togglePanel(1),p=>p.togglePanel(2),p=>p.resumeEditing(),p=>p.record(),p=>p.submit()]){const {p,calls}=setup(false);action(p);await Promise.resolve();assert.equal(p.session.panel,0);assert.deepEqual(calls,[])}
})
test('allowed input still opens panels and submits through the existing state',async()=>{const {p,calls}=setup(true);p.togglePanel(1);assert.equal(p.session.panel,1);p.resumeEditing();assert.equal(p.session.panel,0);p.submit();await Promise.resolve();assert.ok(calls.includes('focus'));assert.ok(calls.includes('send'))})
test('a live permission loss closes the current panel, keyboard and recording',()=>{const {p,calls}=setup(false);p.session.panel=2;p.enforceInputGate();assert.equal(p.session.panel,0);assert.deepEqual(calls,['stopEditing','cancelRecord'])})

test('failed recording preparation leaves the still-mounted editor attached',async()=>{
 const {p,calls}=setup(true)
 p.controller.detach=()=>{throw Error('editor is still mounted')}
 p.state.startRecording=async()=>{p.session.recording=false}
 p.record();await Promise.resolve()
 assert.deepEqual(calls,['stopEditing'])
 assert.equal(p.session.recording,false)
})
