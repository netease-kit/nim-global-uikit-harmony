const fs=require('node:fs'),vm=require('node:vm'),path=require('node:path'),test=require('node:test'),assert=require('node:assert/strict')
const ts=require('/Applications/DevEco-Studio.app/Contents/tools/arktsdoc/node_modules/typescript/lib/typescript.js')
function setup(){
 const callbacks=new Map(),calls=[],frames=[]
 let fullscreen=false
 const ui={postFrameCallback:callback=>frames.push(callback),px2vp:x=>x/3.25,getHostContext:()=>({resourceManager:{getColorSync:id=>id.includes('mask')?0x66000000:id.includes('background')?0xff111418:0xfff2f3f5}})}
 const main={getWindowProperties:()=>({windowRect:{height:2720},isLayoutFullScreen:fullscreen}),getUIContext:()=>ui,getWindowAvoidArea:type=>({topRect:{height:type===0?124:0},bottomRect:{height:type===4?91:0}}),
  setWindowLayoutFullScreen:async value=>{fullscreen=value;calls.push(['full',value])},setWindowBackgroundColor:value=>calls.push(['background',value]),
  setWindowSystemBarProperties:async value=>calls.push(['bars',value]),on:(event,fn)=>callbacks.set(event,fn),off:event=>callbacks.delete(event)}
  const surface={kind:'plain',topInset:0}
 const context={exports:{},require:()=>({OsWindowSurface:{shared:surface},OsWindowSurfaceKind:{Plain:'plain',Profile:'profile',Media:'media',MediaEditor:'media_editor'},FrameCallback:class {},window:{AvoidAreaType:{TYPE_SYSTEM:0,TYPE_KEYBOARD:2,TYPE_NAVIGATION_INDICATOR:4}}}),$r:key=>({id:key}),console}
 const source=fs.readFileSync(path.join(__dirname,'../src/main/ets/view/WindowAppearance.ets'),'utf8').replace(/@ObservedV2\s*/g,'').replace(/@Trace\s*/g,'')
 vm.runInNewContext(ts.transpileModule(source,{compilerOptions:{module:1,target:7}}).outputText,context)
 return {Appearance:context.exports.WindowAppearance,callbacks,calls,main,surface,frames,setFullscreen:value=>{fullscreen=value},fullscreen:()=>fullscreen}
}
test('one window owner measures actual system and gesture safety insets',async()=>{
 const {Appearance:A,main,callbacks}=setup();A.install(main);await Promise.resolve()
 assert.equal(A.shared.top,124/3.25);assert.equal(A.shared.bottom,28)
 assert.equal(A.shared.keyboard,false)
})
test('profile pages and the window share the measured top inset without another asynchronous lookup',async()=>{
 const {Appearance:A,main,surface}=setup();A.install(main);await Promise.resolve()
 assert.equal(surface.topInset,124/3.25)
 assert.equal(A.shared.top,surface.topInset)
 A.release();assert.equal(surface.topInset,0)
})
test('the app paints behind the gesture indicator and both solid material edges use the theme background',async()=>{
 const {Appearance:A,main,calls}=setup();A.install(main);await Promise.resolve()
 assert.equal(calls.find(c=>c[0]==='full')[1],true)
 const bars=calls.find(c=>c[0]==='bars')[1];assert.equal(bars.statusBarColor,'#ff111418');assert.equal(bars.navigationBarColor,'#ff111418')
 assert.equal(calls.find(c=>c[0]==='background')[1],'#ff111418')
})
test('window teardown removes inset and keyboard callbacks without keeping stale safety metrics',async()=>{
 const {Appearance:A,main,callbacks}=setup();A.install(main);await Promise.resolve();A.release()
 assert.equal(callbacks.size,0);assert.equal(A.shared.top,0);assert.equal(A.shared.bottom,0);assert.equal(A.shared.keyboard,false)
})

test('native RESIZE viewport geometry removes bottom safety padding and restores it when the keyboard closes',async()=>{
 const {Appearance:A,main}=setup();A.install(main);await Promise.resolve()
 assert.equal(typeof A.updateViewport,'function')
 A.updateViewport(2720/3.25);assert.equal(A.shared.keyboard,false)
 A.updateViewport(1699/3.25);assert.equal(A.shared.keyboard,true)
 A.updateViewport(2720/3.25);assert.equal(A.shared.keyboard,false)
})

test('profile solid material edge meets the status bar with the same surface, then restores the plain theme',async()=>{
 const {Appearance:A,main,calls,surface}=setup();A.install(main);await Promise.resolve()
 surface.kind='profile';A.apply();let bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.statusBarColor,'#ff111418');assert.equal(bars.navigationBarColor,'#ff111418')
 surface.kind='plain';A.apply();bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.statusBarColor,'#ff111418')
})
test('avatar media extends its black surface and white content through both system bars',async()=>{
 const {Appearance:A,main,calls,surface}=setup();A.install(main);await Promise.resolve()
 surface.kind='media';A.apply();const bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.statusBarColor,'#FF111111');assert.equal(bars.navigationBarColor,'#FF111111')
 assert.equal(bars.statusBarContentColor,'#FFFFFFFF');assert.equal(bars.navigationBarContentColor,'#FFFFFFFF')
})

test('avatar editor keeps the dark status bar but restores the themed gesture surface',async()=>{
 const {Appearance:A,main,calls,surface}=setup();A.install(main);await Promise.resolve()
 surface.kind='media_editor';A.apply();const bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.statusBarColor,'#FF111111');assert.equal(bars.statusBarContentColor,'#FFFFFFFF')
 assert.equal(bars.navigationBarColor,'#ff111418');assert.equal(bars.navigationBarContentColor,'#fff2f3f5')
})

const flush=async()=>{await Promise.resolve();await Promise.resolve()}
function nextFrame(h){const pending=h.frames.splice(0);for(const callback of pending)callback.onIdle(0)}
test('returning from an external call page restores fullscreen and theme without duplicating safety insets',async()=>{
 const h=setup(),A=h.Appearance;A.install(h.main);await flush()
 A.hide();h.setFullscreen(false);A.show();await flush();nextFrame(h);await flush()
 assert.equal(h.fullscreen(),true);assert.equal(A.shared.top,124/3.25);assert.equal(A.shared.bottom,28)
})
test('a call page late async restore after host show is reconciled on the following frame',async()=>{
 const h=setup(),A=h.Appearance;A.install(h.main);await flush();A.hide();A.show()
 await Promise.resolve().then(()=>h.setFullscreen(false))
 nextFrame(h);await flush();assert.equal(h.fullscreen(),true)
})
test('visible host repairs subsequent fullscreen drift on an avoid-area notification',async()=>{
 const h=setup(),A=h.Appearance;A.install(h.main);await flush();A.show();nextFrame(h);await flush()
 h.setFullscreen(false);h.callbacks.get('avoidAreaChange')({});nextFrame(h);await flush()
 assert.equal(h.fullscreen(),true)
})
test('hidden host does not override call window layout or system bars',async()=>{
 const h=setup(),A=h.Appearance;A.install(h.main);await flush();A.show();A.hide()
 h.setFullscreen(false);const count=h.calls.length;A.apply();h.callbacks.get('avoidAreaChange')({})
 nextFrame(h);await flush();assert.equal(h.fullscreen(),false);assert.equal(h.calls.length,count)
})
test('released window ignores queued reconciliation and the next installation owns its own frames',async()=>{
 const h=setup(),A=h.Appearance;A.install(h.main);await flush();A.show();A.release()
 h.setFullscreen(false);const count=h.calls.length;nextFrame(h);await flush()
 assert.equal(h.fullscreen(),false);assert.equal(h.calls.length,count);assert.equal(A.shared.top,0)
})

test('content layout changes repair a late restore even when the OS sends no avoid-area event',async()=>{
 const h=setup(),A=h.Appearance;A.install(h.main);await flush();A.show();nextFrame(h);await flush()
 h.setFullscreen(false);A.contentLayoutChanged();nextFrame(h);await flush();assert.equal(h.fullscreen(),true)
})

test('group profile carries the card surface through the gesture area and restores the plain background',async()=>{
 const {Appearance:A,main,calls,surface}=setup();A.install(main);await Promise.resolve()
 surface.kind='profile';surface.baseColor={id:'app.color.os_surface'};A.apply()
 let bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.statusBarColor,'#fff2f3f5');assert.equal(bars.navigationBarColor,'#fff2f3f5')
 assert.equal(calls.filter(c=>c[0]==='background').at(-1)[1],'#fff2f3f5')
 surface.kind='plain';surface.baseColor=undefined;A.apply()
 bars=calls.filter(c=>c[0]==='bars').at(-1)[1];assert.equal(bars.navigationBarColor,'#ff111418')
})

test('native bottom sheet mask reaches the status bar and closing restores it without tinting the gesture surface',async()=>{
 const {Appearance:A,main,calls}=setup();A.install(main);await Promise.resolve()
 assert.equal(typeof A.setModalMask,'function')
 A.setModalMask({id:'app.color.os_conversation_delete_mask'})
 let bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.statusBarColor,'#ff0a0c0e');assert.equal(bars.navigationBarColor,'#ff111418')
 A.apply();assert.equal(calls.filter(c=>c[0]==='bars').at(-1)[1].statusBarColor,'#ff0a0c0e')
 A.setModalMask();bars=calls.filter(c=>c[0]==='bars').at(-1)[1];assert.equal(bars.statusBarColor,'#ff111418')
 A.setModalMask({id:'app.color.os_conversation_delete_mask'});A.release();A.install(main);await Promise.resolve()
 assert.equal(calls.filter(c=>c[0]==='bars').at(-1)[1].statusBarColor,'#ff111418')
})

test('selection toolbar may own the gesture surface without recoloring the chat status bar',async()=>{
 const {Appearance:A,main,calls,surface}=setup();A.install(main);await Promise.resolve()
 surface.bottomColor={id:'app.color.os_surface'};A.apply()
 let bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.statusBarColor,'#ff111418');assert.equal(bars.navigationBarColor,'#fff2f3f5')
 surface.bottomColor=undefined;A.apply();bars=calls.filter(c=>c[0]==='bars').at(-1)[1]
 assert.equal(bars.navigationBarColor,'#ff111418')
})
