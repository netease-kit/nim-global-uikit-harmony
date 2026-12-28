#!/usr/bin/env node
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../..');
const expected=['chat_core_os','conversation_ui_os','contact_ui_os','message_ui_os','imkit_sample_os'].sort();
const actual=fs.readdirSync(root,{withFileTypes:true}).filter(x=>x.isDirectory()&&x.name!=='docs').map(x=>x.name).sort();
if(JSON.stringify(expected)!==JSON.stringify(actual))throw Error('Overseas root must contain exactly five modules (docs is documentation only)');
if(fs.existsSync(path.join(root,'docs/oh-package.json5'))||fs.existsSync(path.join(root,'docs/src/main/module.json5')))throw Error('docs must not be a business module');
const resources=path.join(root,'chat_core_os/src/main/resources');const types=['string','plural','color','float'];const known={};
for(const type of types){const f=path.join(resources,'base/element',type+'.json');known[type]=new Set(fs.existsSync(f)?JSON.parse(fs.readFileSync(f,'utf8'))[type].map(x=>x.name):[])}
known.media=new Set(fs.readdirSync(path.join(resources,'base/media')).map(x=>x.replace(/\.[^.]+$/,'')));
const languageKeys=[];
for(const lang of ['base','ar','zh_CN']){const entries=JSON.parse(fs.readFileSync(path.join(resources,lang,'element/string.json'),'utf8')).string;const keys=entries.map(x=>x.name);if(new Set(keys).size!==keys.length)throw Error(`Duplicate ${lang} strings`);languageKeys.push(keys.sort())}
if(languageKeys.some(x=>JSON.stringify(x)!==JSON.stringify(languageKeys[0])))throw Error('Three language resource key sets differ');
for(const lang of ['base','ar','zh_CN']){
 const entries=JSON.parse(fs.readFileSync(path.join(resources,lang,'element/plural.json'),'utf8')).plural;
 const keys=entries.map(x=>x.name);
 if(new Set(keys).size!==keys.length||keys.length!==known.plural.size||keys.some(key=>!known.plural.has(key)))throw Error(`Invalid ${lang} plural keys`);
 for(const entry of entries){
  const quantities=entry.value.map(x=>x.quantity);
  if(new Set(quantities).size!==quantities.length||!quantities.includes('other')||quantities.some(x=>!['zero','one','two','few','many','other'].includes(x)))throw Error(`Invalid ${lang} plural quantities: ${entry.name}`);
 }
}
let count=0;
function walk(dir,fn){for(const e of fs.readdirSync(dir,{withFileTypes:true})){const f=path.join(dir,e.name);if(e.isSymbolicLink())throw Error(`Overseas source/resource symlink: ${f}`);if(e.isDirectory())walk(f,fn);else fn(f)}}
for(const module of expected){
 const moduleResources=path.join(root,module,'src/main/resources');
 if(fs.existsSync(moduleResources)){if(fs.lstatSync(moduleResources).isSymbolicLink())throw Error(`Overseas resource root symlink: ${moduleResources}`);walk(moduleResources,()=>{})}
 const manifest=JSON.parse(fs.readFileSync(path.join(root,module,'src/main/module.json5'),'utf8')).module;
 if(manifest.type!==(module==='imkit_sample_os'?'entry':'har'))throw Error(`Wrong module type: ${module}`);
 const pkg=JSON.parse(fs.readFileSync(path.join(root,module,'oh-package.json5'),'utf8'));
 for(const value of Object.values(pkg.dependencies||{})){if(typeof value==='string'&&value.startsWith('file:')){const resolved=path.resolve(root,module,value.slice(5));const domestic=path.resolve(root,'../nimkit');if(resolved===domestic||resolved.startsWith(domestic+path.sep))throw Error(`Domestic file dependency: ${module}/${value}`)}}
 for(const name of Object.keys(pkg.dependencies||{})){if(name.startsWith('@nimkit/'))throw Error(`Domestic UIKit dependency: ${module}/${name}`);if(module==='chat_core_os'&&name.startsWith('@nimkit-overseas/'))throw Error('Core depends on business UI')}
 walk(path.join(root,module,'src/main/ets'),f=>{if(!/\.(ets|ts)$/.test(f))return;count++;const s=fs.readFileSync(f,'utf8');
  if(/from\s+['"]@nimkit\//.test(s))throw Error(`Domestic import: ${f}`);
  if(/(?:private|protected|public|static|readonly|\s)\s*\w+\??\s*:\s*(?:NIMInterface|V2NIM\w*Service)\b/.test(s)&&!f.endsWith('/sdk/ChatCore.ets'))throw Error(`SDK/service field cached: ${f}`);
  if(/new\s+(?:NIMSdk|NIMInterface)|NIMSdk\.(?:newInstance|getInstance)/.test(s)&&!f.endsWith('/sdk/ChatCore.ets'))throw Error(`SDK instance created outside Core: ${f}`);
  for(const m of s.matchAll(/\$r\(['"]app\.(string|plural|color|float|media)\.([^'"]+)['"]\s*[,)]/g)){if(!known[m[1]].has(m[2]))throw Error(`Missing Core resource ${m[1]}.${m[2]} in ${f}`)}
 });
}
console.log(`PASS: independent source/resources (no symlinks or domestic file dependencies), five modules, Core direction, SDK ownership, no domestic dependencies; ${count} sources and ${languageKeys[0].length} three-language keys`);
