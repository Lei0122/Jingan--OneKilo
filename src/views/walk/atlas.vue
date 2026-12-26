<template>
  <main ref="container" aria-label="静安寺城市活动地图"></main>
</template>

<script setup>
import { onMounted, onBeforeUnmount, ref, createVNode, render, getCurrentInstance } from 'vue'
import { request, defineRouteMeta } from '@kesplus/kesplus'
import KPicker from '@kesplus/design-components/lib/stories/materials/business/select/select-picker.vue.js'
import { mountWalk } from '../../walk/app.js'
import '../../walk/style.css'

const container = ref(null)
const context = getCurrentInstance().appContext
let cleanup

async function callWalk(action = 'read', item = {}) {
  const response = await request.post('/walk/city_walk', {
    payload: JSON.stringify({ action, item })
  })
  const body = response?.content ?? response?.data ?? response
  const result = typeof body === 'string' ? JSON.parse(body) : body
  if (!Array.isArray(result?.events) || !Array.isArray(result?.venues) || !Array.isArray(result?.trips)) {
    throw Error('街区漫游接口返回格式错误，请核对 city_walk 的 JSON 返回值。')
  }
  return result
}

// Keep the KES picker tied to the merchant's latest authorized venue list.
function mountPicker(el, venues, draft) {
  const requestOption = { method:'get', url:'venues', label:'title', value:'id', params:[] }
  const pickerContext = Object.create(context)
  pickerContext.provides = Object.create(context.provides)
  pickerContext.provides[Symbol.for('KRequest')] = { get: async () => venues }
  el.replaceChildren()
  function update(value) {
    draft.venue_id = value || ''
    const node = createVNode(KPicker, {
      modelValue: draft.venue_id,
      requestOption,
      'onUpdate:modelValue': update
    })
    node.appContext = pickerContext
    render(node,el)
  }
  update(draft.venue_id)
  return () => render(null,el)
}

onMounted(() => { cleanup = mountWalk(container.value,callWalk,mountPicker) })
onBeforeUnmount(() => cleanup?.())
</script>
<script>
defineRouteMeta({
  name: 'WalkAtlas',
  title: '街区漫游',
  icon: 'Location',
  'keep-alive': false
})
</script>
