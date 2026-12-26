import {drawMap} from './map.js'
import {plan,validate} from './logic.js'

const esc=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
const clock=e=>esc(e.starts.slice(11,16)+' – '+e.ends.slice(11,16))
const options=(values,current)=>values.map(([v,t])=>`<option value="${esc(v)}" ${v===current?'selected':''}>${esc(t)}</option>`).join('')
const categories=['展览','音乐','市集','手作','分享','放映'].map(c=>[c,c])
const button=(label,action,id='',style='')=>`<button type="button" class="${style}" data-do="${action}" data-id="${esc(id)}">${esc(label)}</button>`
const input=(label,name,value='',type='text',max=60)=>`<label>${label}<input name="${name}" type="${type}" value="${esc(value)}" required maxlength="${max}"></label>`

export function mountWalk(root,api,picker,preview=false){
  let hour=-1, zoom=1, expanded=''
  const overlaps=(e,h)=>Number(e.starts.slice(11,16).replace(':',''))<(h+1)*100 && Number(e.ends.slice(11,16).replace(':',''))>h*100
  let data, page='地图探索', selected=[], detail='', draft=null, message='', busy=false
  let detached=false
  let day='', category='', query='', period='', night=false, pinned='', disposePicker
  const venue=id=>data.venues.find(v=>v.id===id)
  const event=id=>data.events.find(e=>e.id===id)
  const mine=()=>data.venues.filter(v=>v.owner_id===data.actor)
  const one=selector=>root.querySelector(selector)
  const pages=['地图探索','活动详情','我的行程','活动管理','场馆管理']
  const routes=['map','detail','itinerary','events','venues']
  function restorePage(){
    const params=new URLSearchParams(location.protocol==='file:'?location.hash.slice(1):location.search)
    const index=routes.indexOf(params.get('walk'))
    page=pages[index]||pages[0]
    detail=params.get('session')||''
    draft=null
    pinned=''
    message=''
    if(data)render()
  }
  function rememberPage(){
    const url=new URL(location.href)
    url.searchParams.set('walk',routes[pages.indexOf(page)])
    if(page===pages[1] && detail)url.searchParams.set('session',detail)
    else url.searchParams.delete('session')
    if(location.protocol==='file:'){
      url.hash=url.searchParams.toString()
      url.search=''
    }
    if(url.href!==location.href)history.pushState(history.state,'',url)
  }
  restorePage()
  window.addEventListener('popstate',restorePage)
  const owned=e=>venue(e.venue_id)?.owner_id===data.actor
  const byTime=(a,b)=>a.starts.localeCompare(b.starts)
  function results(h=hour){
    return data.events.filter(e=>(!day||e.starts.startsWith(day))&&(!category||e.category===category)
      &&(h<0||overlaps(e,h))
      &&(!period||(period==='晚间')===(Number(e.starts.slice(11,13))>=18))
      &&(e.title+venue(e.venue_id).title).toLowerCase().includes(query.toLowerCase()))
      .sort(byTime)
  }
  function card(e,i,manage=false){
    const place=venue(e.venue_id)
    if(page===pages[0]){
      const open=expanded===e.id
      return `<article class="story ${open?'open':''}">
        <button class="cover" data-do="expand" data-id="${esc(e.id)}" aria-label="展开海报 ${esc(e.title)}" aria-expanded="${open}"></button>
        <div><h3>${button(e.title,'detail',e.id,'title')}</h3><small>${esc(e.category)} · ${esc(place.title)}</small></div>
        <div><small>${clock(e)}</small>${button(selected.includes(e.id)?'移出':'加入','toggle',e.id)}</div>
        ${open?`<div class="poster"><em>Jing’an / ${esc(e.category)}</em></div><p>${esc(e.intro)}　${esc(e.starts.slice(0,10))}</p>`:''}</article>`
    }
    return `<article class="${place.id===pinned?'chosen':''}">
      <div><small>${esc(e.starts.slice(5,10))}　${clock(e)}　·　${esc(e.category)}</small>
      <h3>${button(e.title,'detail',e.id,'title')}</h3><span>${esc(i)}　${esc(place.title)}</span></div>
      <div>${manage?button('编辑','edit',e.id)+button('删除','delete',e.id):button(selected.includes(e.id)?'移出':'加入','toggle',e.id)}</div></article>`
  }
  function explore(){
    const rows=results()
    const places=[...new Set(rows.map(e=>e.venue_id))].map(venue)
    const all=results(-1)
    const hours=Array.from({length:24},(_,i)=>i).filter(h=>h>=9&&h<=22||all.some(e=>overlaps(e,h)))
    const focus=venue(pinned)||venue(event(expanded)?.venue_id)
    const x=focus?.x??500,y=focus?.y??500
    const visible=rows.filter(e=>!pinned||e.venue_id===pinned)
    return `<form class="filters"><input aria-label="搜索" name="q" placeholder="活动或场馆名称" value="${esc(query)}">
    <input type="date" aria-label="日期" name="day" value="${esc(day)}">
    <select name="category" aria-label="类型">${options([['','全部类型'],...categories],category)}</select>
    <select name="period" aria-label="时段">${options([['','全天'],['白天','18 点前'],['晚间','18 点起']],period)}</select>
    <button class="primary">筛选</button>${button('重置','reset')}</form>
    <div class="split atlas"><div class="frame">
    <div class="plane" style="width:${zoom*100}%;height:${zoom*100}%;left:${Math.max(100-zoom*100,Math.min(0,50-x*zoom/10))}%;top:${Math.max(100-zoom*100,Math.min(0,50-y*zoom/10))}%">
    ${drawMap(places.map(v=>({...v,heat:rows.filter(e=>e.venue_id===v.id).length,focus:v===focus})))}</div>
    <aside>JING’AN / 01　·　街区示意图</aside>
    <aside class="legend">场次密度　低 <i></i> 高</aside>
    <div class="zoom">${button('＋','in')}${zoom.toFixed(1)}×${button('−','out')}${button('复位','home')}</div>
    ${pinned?`<div class="callout"><b>${esc(venue(pinned).title)}</b> · ${visible.length} 场<br>${esc(venue(pinned).address)} ${button('关闭','unpin')}</div>`:''}</div>
    <section><h2>本日选粹 <em>Index</em> <small>${places.length} 处场馆 · ${rows.length} 场活动</small></h2>
    ${pinned?button('查看全部场馆','unpin'):''}
    <div class="scroll">${visible.map(e=>card(e)).join('')||'当前条件下没有活动，试试重置筛选。'}</div></section></div>
    <div class="timeline">${button('全天','hour','-1',hour===-1?'active':'')}
    <div class="scale">${hours.map(h=>{const n=all.filter(e=>overlaps(e,h)).length
      return `<button data-do="hour" data-id="${h}" aria-label="${h}点 ${n}场" class="${hour===h?'active':''}"><i style="height:${6+Math.min(30,10*n)}px"></i>${h}</button>`}).join('')}
    <input aria-label="拖动选择时段" type="range" min="0" max="${hours.length-1}" value="${Math.max(0,hours.indexOf(hour))}" data-hours="${hours.join(',')}"></div>
    <strong>${hour<0?'全部时段':hour+':00 – '+(hour+1)+':00'}</strong></div>`
  }
  function details(){
    const e=event(detail)||results()[0]||data.events[0]
    if(!e) return '<p>暂无活动</p>'
    const v=venue(e.venue_id)
    return `<div class="split"><div>${drawMap([v])}</div><section>
    ${button('← 返回地图','地图探索')}<h1>${esc(e.title)}</h1>
    <p>${esc(e.category)} · ${esc(e.starts.slice(0,10))}　${clock(e)}</p>
    <p>${esc(e.intro)}</p><h3>${esc(v.title)}</h3><p>${esc(v.address)}</p>
    ${button(selected.includes(e.id)?'移出行程':'加入行程','toggle',e.id,'primary')}
    ${button('查看行程','我的行程')}</section></div>`
  }
  function trips(){
    const {stops,warning}=plan(data.events,selected)
    return `<div class="split"><div>${drawMap(stops.map(e=>venue(e.venue_id)),true)}</div>
    <section><h2>我的行程 · ${stops.length}/4</h2>${stops.map((e,i)=>card(e,i+1)).join('')}
    <p>${esc(stops.length<2?warning:warning?'请移除冲突场次后再保存。':'已按开始时间排序，请自行预留步行时间。')}</p>
    ${button('保存行程','saveTrip','','primary')}${button('继续选活动','地图探索')}
    <h2>已保存</h2>${data.trips.map(t=>button(t.ids.map(id=>event(id)?.title||'已下线').join(' → '),'openTrip',t.id)).join('')||'还没有保存的行程'}</section></div>`
  }
  function manage(){
    if(!data.merchant) return '<p>仅商家可访问</p>'
    const venueMode=page==='场馆管理'
    if(!draft) return `<section><h2>${page}</h2>${button(venueMode?'新增场馆':'发布活动','new','','primary')}
    ${venueMode?mine().map(v=>`<article><div><h3>${esc(v.title)}</h3>${esc(v.address)}</div><div>${button('编辑','edit',v.id)}${button('删除','delete',v.id)}</div></article>`).join(''):
      data.events.filter(owned).sort(byTime).map(e=>card(e,'',true)).join('')}</section>`
    const d=draft
    return `<form class="editor"><h2>${d.id?'编辑':'新增'}${venueMode?'场馆':'活动'}</h2>
    ${input('名称','title',d.title)}
    ${venueMode?input('地址','address',d.address,'text',100)+'<p>点击地图选择场馆位置</p>'+drawMap([d],false,true):
    `<label>场馆<div class="picker"><select name="venue_id" required>${options([['','请选择场馆'],...mine().map(v=>[v.id,v.title])],d.venue_id)}</select></div></label>
    <label>类型<select name="category">${options(categories,d.category)}</select></label>
    ${input('开始','starts',d.starts,'datetime-local')}${input('结束','ends',d.ends,'datetime-local')}
    <label>介绍<textarea name="intro" maxlength="500" required>${esc(d.intro)}</textarea></label>`}
    <button class="primary">保存</button>${button('取消','cancel')}</form>`
  }
  function render(){
    disposePicker?.()
    root.className='strata'+(night?' night':'')
    const content=page===pages[0]?explore():page===pages[1]?details():page===pages[2]?trips():manage()
    root.innerHTML=`<header><b>◎ 静安一公里 <span>✳</span></b><strong>The Jing’an Press</strong>
      <nav>${pages.slice(0,data.merchant?5:3).map(p=>button(p+(p===pages[2]?' '+selected.length:''),p,'',p===page?'active':'')).join('')}</nav></header>
      <div role="status">${esc(message || (page===pages[2] && selected.length>=2 ? plan(data.events,selected).warning : ''))}</div>${content}
      <footer>STRATA　 /　${preview?'本地预览 · 模拟数据保存在当前浏览器':'静安寺城市活动地图'}　${button(night?'日间配色':'夜间配色','theme')}${button('刷新数据','reload')}</footer>`
    if(one('.picker')&&picker) disposePicker=picker(one('.picker'),mine(),draft)
  }
  async function sync(action,item){
    busy=true
    try{
      const fresh=await api(action,item)
      if(detached)return
      data=fresh
      selected=selected.filter(id=>event(id))
      draft=null
      pinned=''
      message=action==='trip'?'行程已保存':action?'已更新':''
      render()
    }catch(err){
      if(!data)root.innerHTML='<p role="status"></p>'+button('重新连接','reload')
      if(!detached)one('[role=status]').textContent=err.message||'请求失败，请重试'
    }finally{busy=false}
  }
  function notify(text){one('[role=status]').textContent=text}
  root.oninput=e=>{
    const slider=e.target
    if(!slider.dataset.hours||busy)return
    hour=Number(slider.dataset.hours.split(',')[slider.value])
    pinned=expanded=message='';zoom=1
    const next=document.createElement('template')
    next.innerHTML=explore()
    one('.atlas').replaceWith(next.content.querySelector('.atlas'))
    one('.timeline strong').textContent=next.content.querySelector('.timeline strong').textContent
    root.querySelectorAll('[data-do="hour"]').forEach(b=>b.classList.toggle('active',Number(b.dataset.id)===hour))
    notify('')
  }
  root.onchange=e=>{
    if(e.target.matches('.filters select,.filters input[type=date]'))one('.filters').requestSubmit()
  }
  root.onsubmit=e=>{
    e.preventDefault()
    if(busy)return
    const fields=Object.fromEntries(new FormData(e.target))
    if(e.target.matches('.filters')){
      query=fields.q.trim()
      category=fields.category
      period=fields.period
      if(period) night=period==='晚间'
      day=fields.day
      hour=-1; expanded=''; zoom=1
      pinned=''
      message=''
      render()
      return
    }
    const item={...draft,...fields,title:fields.title.trim()}
    const action=page===pages[4]?'venue':'event'
    const warning=validate(data,action,item)
    if(warning)return notify(warning)
    sync(action,item)
  }
  root.onclick=e=>{
    if(busy)return
    const map=e.target.closest('.walkmap')
    if(map&&draft){
      const box=map.getBoundingClientRect()
      const x=Math.round((e.clientX-box.left)*1000/box.width)
      const y=Math.round((e.clientY-box.top)*1000/box.height)
      if(Math.hypot(x-500,y-500)>500)return notify('请选择圆内位置')
      Object.assign(draft,{x,y})
      Object.assign(map.querySelector('button').style,{left:x/10+'%',top:y/10+'%'})
      return
    }
    const b=e.target.closest('button')
    if(!b)return
    const {do:action,id,point}=b.dataset
    message=''
    if(point!=null && page===pages[0]){
      pinned=[...new Set(results().map(e=>e.venue_id))][Number(point)]
      expanded=results().find(e=>e.venue_id===pinned)?.id
    }else if(action==='hour'){
      hour=Number(id); pinned=expanded='';zoom=1
    }else if(action==='expand'){
      expanded=expanded===id?'':id
    }else if(['in','out','home'].includes(action)){
      zoom=action==='home'?1:Math.max(1,Math.min(3,zoom+(action==='in'?.5:-.5)))
    }else if(pages.includes(action)){
      page=action
      draft=null
      pinned=''
    }else if(action==='reload')return sync()
    else if(action==='unpin'){pinned=expanded='';zoom=1}
    else if(action==='theme'&&!draft)night=!night
    else if(action==='detail'){detail=id;page=pages[1]}
    else if(action==='reset'){query=day=period=category=pinned=expanded='';hour=-1;zoom=1;night=false}
    else if(action==='toggle'){
      if(selected.includes(id))selected=selected.filter(x=>x!==id)
      else if(selected.length===4)return notify('每次最多选择 4 场活动')
      else selected.push(id)
      message=selected.length>=2?plan(data.events,selected).warning:''
    }else if(action==='saveTrip'){
      const {stops,warning}=plan(data.events,selected)
      if(warning)return notify(warning)
      return sync('trip',{ids:stops.map(e=>e.id)})
    }else if(action==='openTrip')selected=[...data.trips.find(t=>t.id===id).ids]
    else if(action==='cancel')draft=null
    else if(action==='new')draft=page===pages[4]?{x:500,y:500}:{venue_id:'',intro:''}
    else if(action==='edit')draft={...(page===pages[4]?venue(id):event(id))}
    else if(action==='delete'){
      const op=page===pages[4]?'removeVenue':'removeEvent'
      const warning=validate(data,op,{id})
      if(warning)return notify(warning)
      if(confirm('确认删除这条记录？'))return sync(op,{id})
      return
    }else return
    rememberPage()
    render()
  }
  root.innerHTML='<p role="status">正在读取活动…</p>'
  sync()
  return ()=>{
    detached=true
    window.removeEventListener('popstate',restorePage)
    disposePicker?.()
    root.onclick=root.onsubmit=root.onchange=root.oninput=null
  }
}
