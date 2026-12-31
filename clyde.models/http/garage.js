const $=id=>document.getElementById(id)
let state=null,tab='Godot',model,cmd='',checking=false,first=true,poll
const messages={RESOURCE:'资源校验未通过。请检查固件、剩余空间和原厂场景，Roadster 要求已识别 Bayberry。',PARK:'未确认 P 挡，已取消。',FOREIGN:'检测到其他应用的挂载，请先用原工具恢复。',FACTORY:'已是原厂资源。',RESTORE_FIRST:'请先恢复原厂模型。',INCOMPATIBLE:'当前车型、版本或服务状态不匹配。',CHECK:'恢复未通过检查，请保持驻车并查看 /run/clyde-models/job.log。',ROLLBACK:'切换失败，已回退并确认服务运行。',SAME:'该引擎已启用。',ENGINE_OK:'引擎已切换。请检查车身和行车可视化是否正常。',APPLIED:'资源已挂载，服务已运行。请检查实际画面，如有异常立即恢复原厂。',RESTORED:'已恢复原厂模型，保留当前引擎。',WAIT:'正在检查…',BUILDING:'正在校验并准备模型…',APPLYING:'正在重新加载模型…',SWITCHING:'正在切换引擎，请保持驻车…'}
function choose(t,m){
 tab=t
 const group=catalog.filter(i=>i.engine===t)
 model=m||group[0]
 for(const k of ['Godot','Unreal'])$(k).classList.toggle('sel',k===tab)
 $('list').replaceChildren(...group.map(item=>{
 const b=document.createElement('button')
 b.innerHTML='<img><div><b></b><small></small></div>'
 b.children[0].src=item.images[0];b.querySelector('b').textContent=item.name;b.querySelector('small').textContent=item.desc
 b.classList.toggle('sel',item===model)
 b.onclick=()=>{const y=$('list').scrollTop;choose(t,item);$('list').scrollTop=y}
 return b
 }))
 $('title').textContent=model.name;$('desc').textContent=model.desc+' · '+(t==='Godot'?'ARC 10':'Roadster Mod')
 $('views').replaceChildren(...model.images.map((url,i)=>{
 const b=document.createElement('button');b.textContent=i+1;b.onclick=()=>{$('hero').src=url;for(const v of $('views').children)v.classList.toggle('sel',v===b)};return b
 }))
 $('views').firstChild.click();$('views').style.display=model.images.length===1?'none':'flex'
 render()
}
function render(){
 const s=state
 for(const k of ['apply','restore','switch'])$(k).disabled=true
 if(!s){for(const k of ['flag','eng','park'])$(k).textContent='';$('current').textContent='离线预览 · 未连接 PlaidBox';$('note').textContent='可浏览模型，需通过车机检测才能应用。';return}
 const known=['Godot','Unreal'].includes(s.engine),factory=s.model==='factory',conflict=s.model==='foreign'
 const current=factory?'原厂模型':conflict?'外部挂载':catalog.find(m=>m.id===s.model)?.name||'待恢复'
 const allowed=s.park&&!s.busy&&!conflict,usable=allowed&&factory&&known&&s.compatible&&s.flag===(s.engine==='Unreal')
 $('current').textContent='当前 · '+current
 $('flag').textContent='Unreal 开关 · '+(s.flag===null?'未知':s.flag?'开启':'关闭')
 $('park').textContent=s.park?'P 挡已确认':'未确认 P 挡'
 $('eng').textContent='运行中 · '+(known?s.engine:'引擎状态异常')
 $('restore').disabled=!allowed||factory
 $('apply').disabled=!usable||s.engine!==tab
 $('apply').textContent=s.model===model.id?'当前模型':s.engine!==tab?'需切换引擎':'应用模型'
 $('switch').textContent='切换至 '+(s.engine==='Godot'?'Unreal':'Godot')
 $('switch').disabled=!usable
 if(s.msg==='CHECK'&&factory&&allowed&&s.compatible){$('switch').disabled=false;$('switch').textContent='恢复之前的引擎';$('apply').disabled=true}
 $('note').textContent=conflict?messages.FOREIGN:s.busy?(messages[s.msg]||'操作中…'):s.msg==='CHECK'?messages.CHECK:!s.park?'仅预览 · 请确认车辆处于 P 挡，挡位未知时不能操作。':!s.compatible?messages.INCOMPATIBLE:!factory?'切换前先恢复原厂模型。'+(messages[s.msg]||''):!usable?'开关与引擎状态不一致，请检查。':messages[s.msg]||'实验版 · 模型预览来自作者，实际显示取决于车型和固件。'
}
async function call(arg){
 const r=await window.TeslaAppStoreBridge.execHost('',arg)
 if(!r?.ok)throw Error('PlaidBox 执行失败')
 return JSON.parse(r.stdout)
}
async function refresh(){
 if(checking)return
 checking=true;clearTimeout(poll)
 try{state=await call('status');if(first&&['Godot','Unreal'].includes(state.engine)){choose(state.engine,catalog.find(m=>m.id===state.model&&m.engine===state.engine));first=false}}
 catch{state=null}
 checking=false;render()
 if(window.TeslaAppStoreBridge)poll=setTimeout(refresh,state?.busy?1600:9000)
}
function ask(action,title,detail){
 if(!state||state.busy||checking)return
 clearTimeout(poll)
 cmd=action;$('heading').textContent=title;$('explain').textContent=detail+' 请保持 P 挡，等待画面恢复后核对车身、车轮和周围目标显示。';$('prompt').showModal()
}
$('apply').onclick=()=>ask(model.id,'应用 '+model.name+'？','实验车模可能影响行车可视化。使用临时资源，原厂文件保持不变。')
$('restore').onclick=()=>ask('restore','恢复原厂模型？','移除本应用的临时车模并重载当前引擎。不会更改引擎选择。')
$('switch').onclick=()=>{if(state.msg==='CHECK')return ask('rescue','恢复之前的引擎？','尝试重新启动上一次操作前的引擎。');const target=state.engine==='Godot'?'Unreal':'Godot';ask(target,'切换至 '+target+'？','修改 Unreal 功能开关并切换行车可视化服务，期间画面可能短暂消失。不会同时应用模型。')}
$('cancel').onclick=()=>$('prompt').close()
$('prompt').onclose=()=>{if(!checking)refresh()}
$('ok').onclick=async()=>{
 $('prompt').close();clearTimeout(poll);checking=true;state.busy=true;state.msg='WAIT';render()
 try{const result=await call(cmd);if(!result.queued)throw Error();first=true}catch{$('note').textContent='请求未确认，正在重新读取状态…'}
 checking=false;poll=setTimeout(refresh,1000)
}
$('refresh').onclick=refresh
for(const k of ['Godot','Unreal'])$(k).onclick=()=>choose(k)
choose(tab);refresh()
