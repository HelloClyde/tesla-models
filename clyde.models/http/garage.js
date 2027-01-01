'use strict'
const $=id=>document.getElementById(id)
const sections={
  Godot:catalog.filter(m=>m.family==='y'),
  Arc:catalog.filter(m=>m.engine==='Godot'&&m.family!=='y'),
  Unreal:catalog.filter(m=>m.engine==='Unreal')
}
const sectionOf=m=>m.family==='y'?'Godot':m.engine==='Unreal'?'Unreal':'Arc'
const messages={
  WHEELS:'Gemini 19 轮组不适配旧版 ARC，请选择 Model Y 系列。',
  RESOURCE:'资源校验失败。请检查固件和可用空间。Roadster 还需要识别到 Bayberry。',
  PARK:'未确认 P 挡，操作已取消。',
  FOREIGN:'检测到其他工具的挂载。请先用原工具恢复。',
  FACTORY:'已是原厂模型。',
  RESTORE_FIRST:'请先恢复原厂模型。',
  INCOMPATIBLE:'当前仅支持 INFOZ Model Y 2026.26.200.11。请检查车型、版本和引擎状态。',
  CHECK:'恢复未通过检查。请保持驻车，查看 /run/clyde-models/job.log。',
  ROLLBACK:'切换未完成，已回退。请检查当前画面。',
  SAME:'该引擎已启用。',
  NO_LOG:'无法读取可视化日志，已取消应用。请检查 /var/log/apviz/current。',
  NOT_LOADED:'未收到本次模型加载确认，已恢复原厂资源。可在 job.log 检查具体原因。',
  ENGINE_OK:'切换完成。请核对车身、车轮和周围目标。',
  APPLIED:'服务已运行，请核对屏幕上的车模和周围目标。如有异常，保持驻车并恢复原厂。',
  RESTORED:'已恢复原厂模型，保留当前引擎。',
  WAIT:'正在检查车辆状态…',
  BUILDING:'正在校验原厂场景并准备车模…',
  APPLYING:'正在重新加载并确认车模，请保持驻车…',
  NEED_DOWNLOAD:'本地模型不可用，请重新下载后再应用。',
  BUSY:'有任务正在运行，请稍后重试。',
  IN_USE:'当前模型正在使用，恢复原厂后才能删除。',
  NETWORK:'下载失败，请确认车机能访问 GitHub 后重试。',
  UNAVAILABLE:'暂时无法取得模型包，请稍后重试。',
  INVALID:'文件大小或 SHA-256 不匹配，已丢弃本次下载。请重试。',
  INTERRUPTED:'上次下载中断，点击即可重试。',
  CANCELLED:'下载已取消。',
  SPACE:'可用空间不足，请先删除不需要的模型。',
  STORAGE:'无法访问模型缓存，请检查存储空间或权限。',
  REMOVED:'已删除本地模型。预览仍可使用。',
  SWITCHING:'正在切换引擎，请保持驻车…'
}
let state=null,section='Godot',model,view=0,cmd='',first=true,picked=false,checking=false,poll,watch,frame,pending=''
const busyMessages=['WAIT','BUILDING','APPLYING','SWITCHING']
function select(button,on){
  button.classList.toggle('sel',on)
  button.setAttribute('aria-pressed',String(on))
}
function showView(i){
  view=(i+model.images.length)%model.images.length
  $('hero').src=model.images[view]
  $('hero').parentElement.style.setProperty('--backdrop','url("'+model.images[view]+'")')
  $('hero').alt=model.name+' · '+(model.views?.[view]||'视角 '+(view+1))
  Array.from($('views').children).forEach((b,j)=>select(b,j===view))
}
function choose(key,item,byUser=false){
  if(byUser)picked=true
  const changed=key!==section||!model
  const group=sections[key]
  section=key
  model=group.includes(item)?item:group[0]
  for(const k of Object.keys(sections))select($(k),k===key)
  if(changed){
    $('list').replaceChildren(...group.map(entry=>{
      const b=document.createElement('button')
      b.innerHTML='<img alt="" loading="lazy"><div><b></b><small></small></div><span class="local" hidden></span>'
      b.children[0].src=entry.images[0]
      b.querySelector('b').textContent=entry.name
      b.querySelector('small').textContent=entry.desc
      b.onclick=()=>choose(key,entry,true)
      return b
    }))
    $('list').scrollTop=$('list').scrollLeft=0
  }
  Array.from($('list').children).forEach((b,i)=>{
    select(b,group[i]===model)
    if(group[i]===model&&changed){
      if($('list').scrollWidth>$('list').clientWidth)$('list').scrollLeft=b.offsetLeft-$('list').offsetLeft
      else $('list').scrollTop=b.offsetTop-$('list').offsetTop
    }
  })
  $('series').textContent=section==='Godot'?'GODOT  /  MODEL Y':section==='Arc'?'GODOT  /  ARC':'UNREAL  /  ROADSTER'
  $('hero').parentElement.classList.toggle('y',section==='Godot')
  $('title').textContent=model.name
  $('desc').textContent=model.appearance==='fixed'?'固定涂装 · 不显示原车车牌':model.appearance==='factory'?'沿用原车车漆、车牌和轮组':model.desc
  $('preview').hidden=!model.preview3d
  $('views').replaceChildren(...model.images.map((url,i)=>{
    const b=document.createElement('button')
    b.textContent=model.views?.[i]||('视角 '+(i+1))
    b.onclick=()=>showView(i)
    return b
  }))
  $('views').hidden=model.images.length===1
  showView(0)
  render()
}
function note(text,tone=''){
  $('note').textContent=text
  $('note').parentNode.dataset.tone=tone
}
function fileSize(bytes){
  return bytes>=1e6?(bytes/1e6).toFixed(1)+' MB':Math.ceil(bytes/1000)+' KB'
}
const transferErrors=['NETWORK','UNAVAILABLE','INVALID','INTERRUPTED','SPACE','STORAGE']
function showFiles(s){
  const files=s?.files,t=s?.transfer||{}
  const cached=files?.cached||[],broken=files?.broken||[]
  const has=cached.includes(model.id),bad=broken.includes(model.id)
  const current=model.id===s?.model,selected=t.id===model.id
  const downloading=t.active&&t.op==='get',mine=downloading&&selected
  const item=downloading&&catalog.find(m=>m.id===t.id)
  const percent=item?Math.max(0,Math.min(99,Math.floor(100*(files?.received||0)/item.size))):0
  const retry=bad||selected&&transferErrors.includes(t.code)
  const canEdit=!!files&&!files.error&&!s.busy&&s.park&&s.model!=='foreign'&&s.model!=='partial'&&s.msg!=='CHECK'&&!current
  $('availability').textContent=(mine?'下载中 · ':has?'已下载 · ':bad?'需重下 · ':'')+fileSize(model.size)
  $('availability').dataset.state=has?'ready':bad?'warn':''
  $('apply').hidden=!has&&!current
  $('download').hidden=has||current
  $('download').disabled=mine?!!s?.busy:!canEdit||!!t.active
  $('download').classList.toggle('cancel',!!mine)
  $('downloadText').textContent=mine?'取消 '+percent+'%':t.active?'请稍候':retry?'重新下载':'下载模型'
  $('remove').hidden=(!has&&!bad)||current
  $('remove').disabled=!canEdit||!!t.active
  $('progress').hidden=!mine
  $('progress').value=percent
  Array.from($('list').children).forEach((b,i)=>{
    const entry=sections[section][i],mark=b.querySelector('.local')
    const local=cached.includes(entry.id),invalid=broken.includes(entry.id),getting=downloading&&entry.id===t.id
    mark.hidden=!(local||invalid||getting)
    mark.textContent=getting?percent+'%':local?'✓':'!'
    mark.dataset.state=getting?'loading':local?'ready':'warn'
    mark.setAttribute('aria-label',getting?'正在下载 '+percent+'%':local?'已下载':'需要重新下载')
  })
  return {has,bad,selected,item,percent}
}
function render(){
  const s=state
  const {has,bad,selected,item,percent}=showFiles(s)
  $('refresh').setAttribute('aria-busy',String(checking))
  for(const k of ['apply','restore','switch'])$(k).disabled=true
  $('park').classList.toggle('ok',!!s?.park)
  $('apply').textContent='应用模型'
  $('switch').textContent='切换引擎'
  if(!s){
    $('park').textContent='离线预览'
    $('current').textContent='未连接'
    $('eng').textContent=$('flag').textContent='—'
    note(checking?'正在读取状态…':'可离线预览。连接 PlaidBox 后可单独下载模型。')
    return
  }
  const known=['Godot','Unreal'].includes(s.engine),factory=s.model==='factory',conflict=s.model==='foreign'
  const current=factory?'原厂模型':conflict?'外部挂载':catalog.find(m=>m.id===s.model)?.name||'待恢复'
  const allowed=s.park&&!s.busy&&!conflict,usable=allowed&&factory&&known&&s.compatible&&s.flag===(s.engine==='Unreal')
  const blocked=!!s.blocked&&section==='Arc'
  const rescue=s.msg==='CHECK'&&factory&&allowed&&s.compatible
  $('current').textContent=current
  $('flag').textContent=s.flag===null?'未知':s.flag?'开启':'关闭'
  $('park').textContent=s.park?'已确认 P 挡':s.parking==='parked'?'已驻车 · 挡位未知':'未确认 P 挡'
  $('eng').textContent=known?s.engine:'状态异常'
  $('restore').disabled=s.busy||conflict||factory||(!s.park&&s.parking!=='parked')
  $('apply').disabled=!has||!!s.transfer?.active||!usable||s.engine!==model.engine||blocked||rescue
  $('apply').textContent=s.model===model.id?'当前模型':blocked?'仅预览':s.engine!==model.engine?'需切换引擎':!factory?'需先恢复':'应用模型'
  $('switch').textContent=rescue?'恢复之前的引擎':known?'切换至 '+(s.engine==='Godot'?'Unreal':'Godot'):'切换引擎'
  $('switch').disabled=(!usable||!!s.transfer?.active)&&!rescue
  if(conflict)return note(messages.FOREIGN,'warn')
  if(s.busy)return note(messages[s.msg]||'操作中…','warn')
  if(s.msg==='CHECK')return note(messages.CHECK,'warn')
  if(item)return note('正在下载 '+item.name+' · '+percent+'%　'+fileSize(s.files.received||0)+' / '+fileSize(item.size)+'。下载完成后可手动应用。')
  if(s.transfer?.active)return note('正在删除本地模型…')
  if(!s.park)return note(s.parking==='parked'&&!factory?'系统判定已驻车，可恢复原厂。切换模型和引擎仍需确认 P 挡。':'可浏览车模。切换前需确认 P 挡，请稍后刷新状态。','warn')
  if(!s.files||s.files.error)return note(messages.STORAGE,'warn')
  if(selected&&!has&&transferErrors.includes(s.transfer.code))return note(messages[s.transfer.code],'warn')
  if(bad)return note('本地文件不完整或版本已变更，请重新下载。','warn')
  if(!factory)return note(s.model===model.id?messages.APPLIED:'切换前请先恢复原厂模型。','warn')
  if(!s.compatible)return note(messages.INCOMPATIBLE,'warn')
  if(!usable)return note('引擎与开关状态不一致，暂时无法应用。','warn')
  if(['ROLLBACK','NO_LOG','NOT_LOADED','RESOURCE','INCOMPATIBLE'].includes(s.msg))return note(messages[s.msg],'warn')
  if(blocked)return note(messages.WHEELS,'warn')
  if(!has&&selected&&['CANCELLED','REMOVED'].includes(s.transfer.code))return note(messages[s.transfer.code])
  if(!has)return note(s.msg==='NEED_DOWNLOAD'?messages.NEED_DOWNLOAD:'点击「下载模型」只保存这一款。下载后可离线应用，未使用的模型可单独删除。')
  if(s.engine!==model.engine)return note('浏览图库不会切换引擎。应用这款车模需先切换至 '+model.engine+'。')
  if(s.msg==='RESTORED'||s.msg==='ENGINE_OK')return note(messages[s.msg],'ok')
  if(busyMessages.includes(s.msg))return note('上次操作未返回结果，请刷新状态或检查 job.log。','warn')
  if(model.id==='su27')return note('四门对应双翼内外侧挂载，前备箱打开座舱盖，后备箱升起减速板。')
  if(model.id==='bastion')return note('前门打开工具舱，后门放下储物舱。前后备箱分别控制驾驶舱盖和炮塔顶盖。')
  note(model.family==='y'?'保留原车开合动画与外观设置。请在 P 挡下应用。':'实验车模。实际效果取决于车辆配置和固件。')
}
async function call(arg){
  const r=await window.TeslaAppStoreBridge.execHost('',arg)
  if(!r?.ok)throw Error('PlaidBox 执行失败')
  const result=JSON.parse(r.stdout)
  if(arg==='status'&&(!result||typeof result.model!=='string'||typeof result.park!=='boolean'||typeof result.busy!=='boolean'||typeof result.compatible!=='boolean'))throw Error('状态不可用')
  return result
}
function later(delay){
  clearTimeout(poll)
  if(!document.hidden&&!$('prompt').open&&!$('studio').open)poll=setTimeout(refresh,delay)
}
async function refresh(){
  if(checking||$('prompt').open||$('studio').open)return
  checking=true;clearTimeout(poll)
  $('refresh').setAttribute('aria-busy','true')
  try{
    state=await call('status')
    if(first&&!picked&&!state.busy&&['Godot','Unreal'].includes(state.engine)){
      const current=catalog.find(m=>m.id===state.model&&m.engine===state.engine)
      choose(current?sectionOf(current):state.engine,current)
      first=false
    }
  }catch{state=null}
  checking=false;render()
  if($('prompt').open){
    const control=cmd==='restore'?'restore':cmd===model.id?'apply':cmd==='remove:'+model.id?'remove':'switch'
    const expected=control!=='switch'||(state?.msg==='CHECK'?cmd==='rescue':cmd===(state?.engine==='Godot'?'Unreal':'Godot'))
    if(!state||$(control).disabled||!expected)$('prompt').close()
    else $('ok').disabled=false
  }
  if(pending){
    const request=pending;pending=''
    if(!document.hidden&&request===downloadAction()&&!$('download').disabled&&!$('download').hidden&&!$('prompt').open&&!$('studio').open)return transfer(request)
  }
  later(state?.transfer?.active?800:state?.busy?1400:state?.park?8500:3500)
}
function downloadAction(){
  return (state?.transfer?.active&&state.transfer.id===model.id?'cancel:':'get:')+model.id
}
async function transfer(action){
  if(checking||!state||state.busy)return
  checking=true;clearTimeout(poll)
  const [op,id]=action.split(':')
  state.transfer={active:true,op:op==='remove'?op:'get',id,code:'RUNNING'}
  if(op==='get')state.files.received=0
  render()
  $('download').disabled=true
  $('remove').disabled=true
  if(op==='cancel')note('正在取消下载…')
  try{
    const result=await call(action)
    if(!result.queued&&result.error!=='FINISHED')note(messages[result.error]||'请刷新后重试。','warn')
  }catch{note('请求未确认，正在重新读取下载状态…','warn')}
  checking=false;later(300)
}
$('download').onclick=()=>{
  if(checking){pending=downloadAction();return}
  transfer(downloadAction())
}
$('remove').onclick=()=>ask('remove:'+model.id,'删除 '+model.name+'？','将删除本地的 '+fileSize(model.size)+' 模型文件。保留图库和预览，需要时可重新下载。')
function ask(action,title,detail){
  if(!state||state.busy||$('prompt').open)return
  clearTimeout(poll)
  cmd=action
  $('ok').disabled=checking
  $('heading').textContent=title
  $('explain').textContent=detail+(action.startsWith('remove:')?'':' 请保持驻车，等待画面恢复并核对车身、车轮和周围目标显示。')
  $('ok').textContent=action.startsWith('remove:')?'删除':'确认'
  $('prompt').showModal()
}
$('apply').onclick=()=>ask(model.id,'应用 '+model.name+'？','这会临时替换自车外观并重载行车可视化，期间画面可能短暂消失。'+(model.appearance==='fixed'?'本款固定涂装，不显示车牌。模型按原车长度等比缩放，外形宽于原车，请勿据此判断车距。':''))
$('restore').onclick=()=>ask('restore','恢复原厂模型？','移除本应用的临时模型并重载当前引擎。不会更改引擎选择。')
$('switch').onclick=()=>{
  if(state.msg==='CHECK')return ask('rescue','恢复之前的引擎？','尝试重新启动上一次操作前的引擎。')
  const target=state.engine==='Godot'?'Unreal':'Godot'
  ask(target,'切换至 '+target+'？','修改 Unreal 开关并切换行车可视化服务，期间画面可能短暂消失。不会同时应用模型。')
}
$('cancel').onclick=()=>$('prompt').close()
$('prompt').onclose=()=>{if(!checking)later(300)}
$('ok').onclick=async()=>{
  if(!cmd||checking||!$('prompt').open)return
  const action=cmd;cmd=''
  if(action.startsWith('remove:')){$('prompt').close();return transfer(action)}
  checking=true;$('prompt').close();clearTimeout(poll)
  state.busy=true;state.msg='WAIT';render()
  try{
    if(!(await call(action)).queued)throw Error()
    if(catalog.some(m=>m.id===action)||['Godot','Unreal'].includes(action)){first=true;picked=false}
  }catch{note('请求未确认，正在重新读取状态…','warn')}
  checking=false;later(1200)
}
let start
$('hero').onpointerdown=e=>{start=e.clientX}
$('hero').onpointerup=e=>{if(start!=null&&Math.abs(start-e.clientX)>45)showView(view+(e.clientX<start?1:-1));start=null}
$('hero').onpointercancel=()=>{start=null}
function unload(){
  clearTimeout(watch)
  if(frame){frame.remove();frame=null}
}
function unavailable(){unload();$('fallback').hidden=false}
$('preview').onclick=()=>{
  if(!model.preview3d||$('studio').open)return
  clearTimeout(poll)
  $('fallback').hidden=true
  $('studio').showModal()
  frame=document.createElement('iframe')
  frame.sandbox='allow-scripts'
  frame.title=model.name+' 互动预览'
  frame.src='stage.html?v=020&model='+model.id
  $('studio').append(frame)
  watch=setTimeout(unavailable,18000)
}
window.addEventListener('message',e=>{
  if(!frame||e.source!==frame.contentWindow)return
  if(e.data==='garage-preview-ready')clearTimeout(watch)
  if(e.data==='garage-preview-failed')unavailable()
})
$('exit').onclick=()=>$('studio').close()
$('studio').onclose=()=>{unload();refresh()}
document.addEventListener('visibilitychange',()=>{
  if(document.hidden){
    pending=''
    clearTimeout(poll)
    for(const id of ['studio','prompt'])if($(id).open)$(id).close()
    unload()
  }else refresh()
})
$('refresh').onclick=refresh
for(const [k,items] of Object.entries(sections)){
  $(k).querySelector('span').textContent=items.length
  $(k).onclick=()=>choose(k,null,true)
}
choose(section)
refresh()
