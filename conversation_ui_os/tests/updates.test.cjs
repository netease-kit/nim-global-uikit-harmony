const fs=require('node:fs');const vm=require('node:vm');const path=require('node:path');const assert=require('node:assert/strict');
const ts=require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
const file=path.join(__dirname,'../src/main/ets/model/ConversationUpdates.ets');
const output=ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText;
const c={exports:{},Map,Set};vm.runInNewContext(output,c);const {mergeConversations,removeConversations}=c.exports;
const a={conversationId:'a',sortOrder:2},b={conversationId:'b',sortOrder:1},fresh={conversationId:'a',sortOrder:4},z={conversationId:'z',sortOrder:3};
const merged=mergeConversations([a,b],[fresh,z]);assert.equal(merged.length,3);assert.equal(merged[0],fresh);assert.equal(merged[1],z);assert.equal(merged[2],b);assert.equal(a.sortOrder,2);
const removed=removeConversations(merged,['z']);assert.equal(removed.length,2);assert.equal(removed[0],fresh);assert.equal(removed[1],b);
console.log('PASS: SDK conversation merge preserves identity, deduplicates, sorts and removes');
