export function drawMap(places, ordered=false, editing=false){
  const roads=['M-20 620L290 480 500 500 740 430 1050 320','M300 -40L385 350 465 540 320 1030','M60 -30L223 320 356 506','M-10 400L380 355 1060 99','M563 -30L614 450 662 1050','M-30 826L258 713 760 615 1030 520','M756 -20L815 400 947 1040','M-20 930L290 825 1030 705','M-10 205L295 150 955 10']
  const labels=[[180,373,'愚园路',-7],[710,413,'南京西路',-19],[260,696,'延安中路',-12],[362,780,'华山路',-72],[625,246,'常德路',82]]
  const line=places.map(p=>p.x+','+p.y).join(' ')
  return `<div class="walkmap">
  <svg viewBox="0 0 1000 1000" preserveAspectRatio="none" role="img" aria-label="静安寺周边一公里街区示意图">
   <defs><pattern id="tiles" width="91" height="70" patternUnits="userSpaceOnUse" patternTransform="rotate(-14)">
   <rect x="5" y="5" width="78" height="56" rx="5" fill="var(--blocks)"/>
   <path d="M45 2v60" stroke="var(--ground)" stroke-width="7"/></pattern></defs>
   <rect width="1000" height="1000" fill="url(#tiles)"/>
   <path d="M460 554L586 510 615 628 423 666Z M36 650L160 589 203 691 41 772Z M712 113L745 240 841 210 800 88Z" fill="var(--park)"/>
   ${roads.map(d=>'<path d="'+d+'" stroke="var(--road)" stroke-width="24" fill="none"/>').join('')}
   <circle cx="500" cy="500" r="494" fill="none" stroke="currentColor" opacity=".55" stroke-dasharray="7 7" stroke-width="2"/>
   ${labels.map(([x,y,t,r])=>`<text transform="translate(${x} ${y}) rotate(${r})">${t}</text>`).join('')}
   <text x="470" y="606">静安公园</text>
   <text x="448" y="493" style="font-size:34px;font-weight:bold">静安寺</text>
   ${ordered?'<polyline points="'+line+'" stroke="var(--accent)" stroke-width="7" stroke-dasharray="13 6" fill="none"/>':''}
  </svg>
  ${places.map((p,i)=>`<button type="button" data-point="${i}" class="${p.focus?'hot':''}" aria-label="地点 ${i+1}" style="left:${p.x/10}%;top:${p.y/10}%;--heat:${Math.min(240,90+45*(p.heat||0))}px">${editing?'＋':i+1}${p.heat?'<span>'+String(p.title).replaceAll('&','&amp;').replaceAll('<','&lt;')+'</span>':''}</button>`).join('')}
  <small>静安寺 1 km · ${ordered?'到访顺序示意':'模拟点位'}</small></div>`
}
