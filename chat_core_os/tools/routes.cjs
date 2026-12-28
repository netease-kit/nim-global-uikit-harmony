#!/usr/bin/env node
// 页面归属各模块原生映射；Core仅生成可引用的完整名称常量。
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../..');
const modules=['conversation_ui_os','contact_ui_os','message_ui_os','imkit_sample_os'];
const found=new Map(),constants=new Set();
for(const module of modules){
 const file=path.join(root,module,'src/main/resources/base/profile/route_map.json');
 const map=JSON.parse(fs.readFileSync(file,'utf8')).routerMap;
 for(const route of map){
  if(found.has(route.name))throw Error(`Duplicate route ${route.name}: ${module}/${found.get(route.name)}`);
  const source=path.join(root,module,route.pageSourceFile);
  if(!fs.existsSync(source))throw Error(`Missing page: ${source}`);
  const body=fs.readFileSync(source,'utf8');
  if(!new RegExp(`export\\s+function\\s+${route.buildFunction}\\s*\\(`).test(body))throw Error(`Missing exported Builder: ${route.name}`);
  const name=route.name.replace(/^Os/,'').replace(/([a-z0-9])([A-Z])/g,'$1_$2').toUpperCase();
  if(constants.has(name))throw Error(`Duplicate route constant: ${name}`);
  constants.add(name);found.set(route.name,name);
 }
}
const text='/** 由chat_core_os/tools/routes.cjs从业务模块原生route_map生成；不持页面或Builder。 */\nexport class RouteNames {\n'+Array.from(found,([name,key])=>`  static readonly ${key}: string = '${name}'`).join('\n')+'\n}\n';
const output=path.join(root,'chat_core_os/src/main/ets/navigation/RouteNames.ets');
if(process.argv.includes('--check')){
 if(fs.readFileSync(output,'utf8')!==text)throw Error('RouteNames is stale; run node chat_core_os/tools/routes.cjs');
}else fs.writeFileSync(output,text);
for(const module of modules){
 function walk(dir){for(const entry of fs.readdirSync(dir,{withFileTypes:true})){const f=path.join(dir,entry.name);if(entry.isDirectory())walk(f);else if(f.endsWith('.ets')){const text=fs.readFileSync(f,'utf8');for(const m of text.matchAll(/RouteNames\.([A-Z_]+)/g)){if(!constants.has(m[1]))throw Error(`Unknown route constant ${m[1]} in ${f}`)}}}}
 walk(path.join(root,module,'src/main/ets'));
}
console.log(`PASS: ${found.size} native routes, unique names, exported Builders and Core references`);
