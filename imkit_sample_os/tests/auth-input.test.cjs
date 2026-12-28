const fs=require('node:fs');const path=require('node:path');const vm=require('node:vm');const assert=require('node:assert/strict');
const ts=require('/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript/lib/typescript.js');
const file=path.join(__dirname,'../src/main/ets/auth/AuthValidation.ets');
const output=ts.transpileModule(fs.readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText;
const context={exports:{}};vm.runInNewContext(output,context);const {isAccountValid,isPasswordValid,isCredentialValid}=context.exports;
assert.equal(isAccountValid('uikit0-99'),true);assert.equal(isAccountValid(''),false);assert.equal(isAccountValid('   '),false);assert.equal(isAccountValid('a b'),false);
assert.equal(isPasswordValid('uikit1234'),true);assert.equal(isPasswordValid(''),false);
assert.equal(isCredentialValid({imAccid:'a',imToken:'t'}),true);assert.equal(isCredentialValid({imAccid:'',imToken:'t'}),false);assert.equal(isCredentialValid({imAccid:'a',imToken:''}),false);
console.log('PASS: account/password/credential assertions');
