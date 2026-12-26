<template>
  <div v-if="account && account!=='platformAdmin'" class="ja-check">
    <JinganInsights v-if="listing && venues" :key="account" :listing="listing" :venues="venues" :merchant="account.startsWith('merchant')" @detail="openDetail" />
    <span>{{ status }} · 静安一公里</span>
    <button :disabled="loading" @click="check">{{ loading?'核对中…':'验证金仓连接' }}</button>
  </div>
  <iframe v-if="account && (account==='platformAdmin'||(listing&&venues))" :data-venues="venues" :data-listing="listing" :key="account+revision" :name="account" ref="frame" title="静安一公里 V1.2" :src="url" @load="listen"
    style="display:block;width:100%;height:calc(100vh - 80px);border:0" />
  <p v-else>{{status}}</p>
</template>
<script setup>
import JinganInsights from './JinganInsights.vue'
function openDetail(row){
 if(child)child.location.hash='detail?event_id='+encodeURIComponent(row.event_id)+'&session_id='+encodeURIComponent(row.session_id)
}
import {onMounted,ref, computed, onBeforeUnmount} from 'vue'
import {useUserInfo,usePost} from '@kesplus/kesplus'
const venues=ref('[]')
const listing=ref(""),revision=ref(0)
const status=ref('等待活动列表')
const {run,loading}=usePost('/walk/activities_v12',{},{
  manual:true,
  onSuccess(response){
    try{
      const raw=response?.data??response
      const data=Array.isArray(raw)?raw[0]?.result:raw?.result??raw
      const rows=Array.isArray(raw)&&!raw[0]?.result?raw:(typeof data==='string'?JSON.parse(data):data)?.rows??raw?.rows
      if(!Array.isArray(rows)||rows.some(r=>!r.session_id||!r.event_id)) throw Error()
      listing.value=JSON.stringify(rows);revision.value++
      status.value=account.value?.startsWith('merchant')?'管理中共 '+rows.length+' 场 · 已公开 '+rows.filter(r=>r.visible===true).length+' 场':'金仓活动列表 · 共 '+rows.length+' 个可见场次'
    }catch{status.value='返回格式 '+Object.keys(response||{}).slice(0,5).join(',')}
  },
  onError(e){status.value='接口未接通 '+String(e?.message||e?.code||'请检查登录').slice(0,80)}
})
onMounted(()=>{if(account.value&&account.value!=='platformAdmin')check()})
const shop=usePost('/walk/shop_live12',{},{
 manual:true,
 onSuccess(response){
  const raw=response?.data??response
  const data=raw?.result??raw
  const result=typeof data==='string'?JSON.parse(data):data
  if(result?.venues){venues.value=JSON.stringify(result.venues);return}
  if(result?.event_id||result?.venue_id){
   status.value='已保存到金仓'
   check()
  }else status.value='未确认商家保存结果，请刷新核对'
 },
 onError(e){status.value='商家接口未成功 '+String(e?.message||'请刷新').slice(0,100)}
})
function check(){
  if(account.value?.startsWith('merchant')){
    venues.value=''
    shop.run({payload:JSON.stringify({action:'places'})})
  }
  status.value='正在读取当前账号的可见场次'
  run({})
}
import localProfiles from './profiles.local.js'
const info=useUserInfo()
// Presentation only. Business authorization belongs to the authenticated server.
const account=computed(()=>{
 const u=info.value||{}
 const names=[u.username,u.userName,u.account].filter(Boolean)
 return Object.keys(localProfiles).find(key=>localProfiles[key] && names.includes(localProfiles[key]))
})
import {useRouter,useRoute} from 'vue-router'
const frame=ref(null),router=useRouter(),route=useRoute()
const view=route.path==='/home'?'map':route.path.split('/').pop()
const params=new URLSearchParams()
if(view==='detail')for(const key of ['event_id','session_id']){
  const id=route.query[key]
  if(typeof id==='string' && /^[1-9][0-9]*$/.test(id))params.set(key,id)
}
const url=computed(()=>(account.value==='platformAdmin'?'/jingan-v12.html#':'/jingan-live.html#')+view+(params.toString()?'?'+params:''))
let child
function sync(){
  if(account.value!=='platformAdmin')return
  const hash=child.location.hash.slice(1)
  if(/^(map|detail|itinerary|bookings|events|venues)(\?event_id=\d+&session_id=\d+)?$/.test(hash))
    router.replace('/jingan/'+hash)
}
const reserve=usePost('/walk/reserve_live12',{},{
 manual:true,
 onSuccess(response){
   const raw=response?.data??response
   let result=raw?.result??raw
   if(typeof result==='string')result=JSON.parse(result)
   if(!result?.session_id){status.value='预约响应待核对';return}
   status.value=(result.mine?'预约成功':'已取消预约')+' · 金仓场次 '+result.session_id
   child?.applyReservation(result)
 },
 onError(e){status.value='预约未成功 '+String(e?.message||'请刷新后重试').slice(0,100)}
})
const trips=usePost('/walk/trip_live12',{},{
 manual:true,
 onSuccess(response){
  const raw=response?.data??response
  let result=raw?.result??raw
  if(typeof result==='string')result=JSON.parse(result)
  if(!Array.isArray(result?.trips)){status.value='行程响应待核对';return}
  child?.syncTrips?.(result.trips);status.value='行程已同步 · 共 '+result.trips.length+' 条'
 },
 onError(e){status.value='行程接口未成功 '+String(e?.message||'请刷新').slice(0,100)}
})
function listen(){child=frame.value.contentWindow;
if(account.value?.startsWith('merchant'))child.addEventListener('shop12',({detail})=>{
 if(shop.loading.value)return
 status.value='正在保存到金仓'
 shop.run({payload:JSON.stringify(detail)})
})

if(account.value?.startsWith('visitor')){
 child.addEventListener('trips12',({detail})=>{if(!trips.loading.value)trips.run({payload:JSON.stringify(detail)})})
 trips.run({payload:JSON.stringify({action:'history'})})
}

child.addEventListener('reserve12',({detail})=>{
 if(reserve.loading.value||!account.value?.startsWith('visitor'))return
 status.value='金仓正在处理预约'
 reserve.run({payload:JSON.stringify(detail)})
})
child.addEventListener('hashchange',sync)}
onBeforeUnmount(()=>child?.removeEventListener('hashchange',sync))
</script>
<style scoped>
.ja-check{display:flex;flex-wrap:wrap;align-items:center;justify-content:flex-end;gap:12px;padding:5px 18px;background:#faf8f1;color:#193ea5;font-size:13px}
.ja-check button{border:1px solid currentColor;border-radius:18px;padding:4px 12px;color:inherit;background:transparent;cursor:pointer}
</style>
