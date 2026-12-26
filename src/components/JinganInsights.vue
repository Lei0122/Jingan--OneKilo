<template>
  <button class="open" @click="show">范围查询与统计</button>
  <Teleport to="body"><div v-if="mounted" class="veil" role="dialog" aria-labelledby="ins-title" @click.self="mounted=false">
    <section>
      <header><div><small>静安一公里　/　{{ merchant?'我的公开场次':'公开活动' }}</small><h2 id="ins-title">范围查询与统计</h2></div><button @click="mounted=false">关闭 ×</button></header>
      <form @submit.prevent="search">
        <label>开始日期<input required type="date" v-model="from"></label>
        <label>结束日期（含）<input required type="date" :min="from" v-model="to"></label>
        <label>场馆<k-picker v-if="mounted" :key="places" v-model="venue" placeholder="全部场馆" :request-option="source" /></label>
        <label>活动类别<select v-model="category"><option value="">全部类别</option><option>展览</option><option>演出</option><option>市集</option></select></label>
        <label>活动名称<input type="search" v-model.trim="kw" placeholder="输入关键词" maxlength="100"></label>
        <div class="actions"><button class="primary" :disabled="loading">查询</button><button type="button" @click="reset">重置</button></div>
      </form>
      <p role="status">{{ loading?'正在查询金仓…':error||caption }}</p>
      <template v-if="!error&&!loading&&rows.length">
        <div class="metrics"><b>{{ rows.length }} 场</b><b>{{ new Set(rows.map(r=>r.venue_id)).size }} 个场馆</b><b>有效预约 {{ total }} 人次</b></div>
        <div class="plots">
          <article><h3>各时段进行中的场次</h3>
            <div class="bars"><div v-for="h in hours" :key="h.hour" :title="h.hour+' 点 · '+h.n+' 场'"><strong>{{ h.n }}</strong><i :style="{height:(h.n*72/peak)+'px'}"></i>{{ h.hour }}</div></div>
            <small>按小时统计，跨小时场次会重复计入。多日按相同时段合计。</small>
          </article>
          <article><h3>活动类别</h3><div class="cat" v-for="c in ['展览','演出','市集']" :key="c">{{c}}<meter min="0" :max="rows.length" :value="count(c)"></meter>{{ count(c) }} 场</div></article>
        </div>
        <table><thead><tr><th>活动与场次</th><th>场馆</th><th>日期与时间</th><th>预约 / 限额</th></tr></thead>
        <tbody><tr v-for="r in rows" :key="r.session_id"><td><button class="link" @click="detail(r)">{{r.event_name}} · {{r.session_id}}</button></td><td>{{r.venue_name}}</td><td>{{r.start_at.slice(5)}} – {{r.end_at.slice(11)}}</td><td>{{+r.capacity?r.booked+' / '+r.capacity:'无需预约'}}</td></tr></tbody></table>
      </template>
    </section>
  </div></Teleport>
</template>
<script setup>
import {ref,computed,provide} from 'vue'
import {usePost} from '@kesplus/kesplus'
import KPicker from '@kesplus/design-components/lib/stories/materials/business/select/select-picker.vue.js'
const props=defineProps({venues:String,listing:String,merchant:Boolean})
const emit=defineEmits(['detail'])
const mounted=ref(false),from=ref('2026-12-26'),to=ref('2026-12-27'),kw=ref(''),category=ref(''),venue=ref('')
const rows=ref([]),caption=ref(''),error=ref('')
const places=computed(()=>{
  const list=JSON.parse((props.merchant?props.venues:props.listing)||'[]')
  return Array.from(new Map(list.map(r=>[String(r.venue_id),{id:String(r.venue_id),name:r.venue_name}])).values())
})
// 复用当前会话已从金仓读取的场馆，不另传商家编号。
provide(Symbol.for('KRequest'),{get:async()=>places.value})
const source={url:'session-venues',method:'get',label:'name',value:'id',params:[]}
let label=''
const {run,loading}=usePost('/walk/insights12',{},{
  manual:true,
  onSuccess(res){
    const data=res?.data??res
    if(!Array.isArray(data?.rows)){error.value='未能读取场次列表';return}
    rows.value=data.rows
    caption.value=label+(data.rows.length?'':' · 无匹配场次')
  },
  onError(e){error.value='查询失败 · '+String(e?.message||'请重试').slice(0,80)}
})
function show(){mounted.value=true;search()}
function reset(){from.value='2026-12-26';to.value='2026-12-27';venue.value=kw.value=category.value='';search()}
function search(){
  if(loading.value)return
  if(!from.value||!to.value||to.value<from.value){error.value='请检查日期顺序';return}
  error.value=''
  const end=new Date(to.value+'T00:00:00Z')
  end.setUTCDate(end.getUTCDate()+1)
  label=[from.value+' 至 '+to.value,places.value.find(x=>x.id===venue.value)?.name,category.value,kw.value].filter(Boolean).join(' · ')
  run({payload:JSON.stringify({from_at:from.value+' 00:00:00',until_at:end.toISOString().slice(0,10)+' 00:00:00',venue:venue.value||'',category:category.value,kw:kw.value})})
}
const total=computed(()=>rows.value.reduce((n,r)=>n+Number(r.booked),0))
const count=c=>rows.value.filter(r=>r.category===c).length
const hours=computed(()=>{
 const slots=rows.value.map(r=>[Number(r.start_at.slice(11,13)),Number(r.end_at.slice(11,13))+(r.end_at.slice(14)!=='00'?1:0)])
 const first=Math.min(10,...slots.map(r=>r[0])),last=Math.max(22,...slots.map(r=>r[1]))
 return Array.from({length:last-first},(_,i)=>({hour:first+i,n:slots.filter(([a,b])=>a<=first+i&&b>first+i).length}))
})
const peak=computed(()=>Math.max(1,...hours.value.map(h=>h.n)))
function detail(r){mounted.value=false;emit('detail',r)}
</script>
<style scoped>
button{cursor:pointer;border:1px solid #bbc9de;background:white;border-radius:18px;padding:6px 14px;color:#193ea5;font:inherit}
.open,.primary{background:#1c4299;color:white;border:0}
.veil{position:fixed;inset:0;background:#10274f66;z-index:2000;display:grid;place-items:center}.veil section{overflow:auto;box-sizing:border-box;padding:0;width:min(880px,94vw);max-height:88vh;border:0;border-radius:22px;margin:auto;color:#173568;background:#fffdf7;font:14px/1.5 system-ui}

section{padding:24px}
header,.metrics,.actions,.cat{display:flex;align-items:center;gap:12px}
header{justify-content:space-between}
h2,h3{margin:4px 0 12px}
form,.plots{display:grid;gap:14px;grid-template-columns:repeat(3,minmax(0,1fr))}
label{display:grid;gap:4px}
input,select{font:inherit;border:1px solid #ccd5e6;border-radius:8px;padding:5px 9px;background:white;color:inherit;width:100%;box-sizing:border-box}
.actions{align-self:end}
.metrics{justify-content:space-around;background:#edf3ff;border-radius:14px;padding:14px;flex-wrap:wrap;font-size:17px}
.plots{grid-template-columns:2fr 1fr;margin:18px 0}
.bars{display:flex;align-items:end;justify-content:space-between;overflow:auto;gap:4px}
.bars div{display:grid;text-align:center;flex:1;font-size:12px;min-width:17px}
i{background:#315cc1;border-radius:5px 5px 0 0}
.cat{margin:14px 0}
meter{flex:1;min-width:40px}
table{border-collapse:collapse;width:100%;text-align:left}
td,th{padding:8px 4px;border-bottom:1px solid #d9e2ef}
.link{padding:0;background:none;border:0;text-decoration:underline;text-underline-offset:3px}
small{color:#576982}
@media(max-width:650px){form{grid-template-columns:1fr 1fr}.plots{grid-template-columns:1fr}section{padding:14px}table{font-size:12px}}
</style>
