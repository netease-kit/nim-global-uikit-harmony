const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
const ts=require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
const source=fs.readFileSync(path.join(__dirname,'../../imkit_sample_os/src/main/ets/auth/SessionState.ets'),'utf8');
const c={exports:{},require:()=>({}),ObservedV2:base=>class extends base{constructor(...args){super(...args);this.__observedReady=true}},Trace:()=>{},console};
vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{module:1,target:7,experimentalDecorators:true}}).outputText,c);
const Type=c.exports.SessionState;assert.equal(Type.shared.__observedReady,true,'shared must be constructed through decorated class, after ObservedV2 has run');assert.equal(Type.shared,Type.shared,'shared is stable');console.log('PASS: observed singleton created after decorator registration');
