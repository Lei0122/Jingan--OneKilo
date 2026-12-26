export function plan(events, ids) {
  const stops=events.filter(e=>ids.includes(e.id)).sort((a,b)=>a.starts.localeCompare(b.starts))
  let warning=''
  if(stops.length!==ids.length) warning='部分场次已变更，请重新选择'
  else if(stops.length<2 || stops.length>4) warning='请选择同一天的 2–4 场活动'
  else if(stops.some(e=>e.starts.slice(0,10)!==stops[0].starts.slice(0,10))) warning='行程需在同一天内完成'
  else {
    const index=stops.findIndex((e,i)=>i>0 && e.starts<stops[i-1].ends)
    if(index>0) warning='时间冲突：'+stops[index-1].title+' 与 '+stops[index].title
  }
  return {stops,warning}
}

export function validate(data, action, item) {
  if(action==='trip') return plan(data.events,item.ids).warning
  if(!data.merchant) return '仅商家可管理活动和场馆'
  const owned=id=>data.venues.some(v=>v.id===id && v.owner_id===data.actor)
  if(action==='venue' || action==='removeVenue'){
    if(item.id && !owned(item.id)) return '只能维护自己的场馆'
    if(action==='removeVenue') return data.events.some(e=>e.venue_id===item.id)?'场馆仍有关联活动':''
    if(!item.title.trim() || !item.address.trim()) return '请填写场馆名称和地址'
    if(data.venues.some(v=>v.id!==item.id && v.title===item.title)) return '已有同名场馆'
    if(![item.x,item.y].every(Number.isInteger) || Math.hypot(item.x-500,item.y-500)>500) return '请选择静安寺 1 km 圆内的点位'
    return ''
  }
  if(item.id){
    const old=data.events.find(e=>e.id===item.id)
    if(!old || !owned(old.venue_id)) return '只能维护自己发布的活动'
    if(data.trips.some(t=>t.ids.includes(item.id))) return '场次已有行程引用，无法更改'
  }
  if(action==='removeEvent') return ''
  if(!owned(item.venue_id)) return '请选择自己的场馆'
  if(!item.title.trim() || !item.intro.trim() || !item.category) return '请填写活动名称、类别和介绍'
  if(!item.starts || !item.ends || item.starts>=item.ends || item.starts.slice(0,10)!==item.ends.slice(0,10)) return '结束时间须晚于开始时间，且为同一天'
  return ''
}

export function previewStore(initial) {
  const key='strata.preview.v1'
  return async (action='read',item={})=>{
    const data=JSON.parse(localStorage.getItem(key)||'null')||initial()
    if(action==='read') return data
    const error=validate(data,action,item)
    if(error) throw Error(error)
    if(action==='trip'){
      data.trips.unshift({id:crypto.randomUUID(),ids:plan(data.events,item.ids).stops.map(e=>e.id)})
    }else{
      const venue=action==='venue'||action==='removeVenue'
      const rows=venue?data.venues:data.events
      const index=rows.findIndex(row=>row.id===item.id)
      if(action.startsWith('remove')) rows.splice(index,1)
      else if(index>=0) Object.assign(rows[index],item)
      else rows.push({...item,id:crypto.randomUUID(),owner_id:data.actor})
    }
    localStorage.setItem(key,JSON.stringify(data))
    return data
  }
}
