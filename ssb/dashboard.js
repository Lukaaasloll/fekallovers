function antHistoryView(h) {
  if (!h || h.player!==acc) return "";
  const rounds=listOf(h.rounds).slice(0,20);
  return `<section class="panel night"><div class="row"><span class="purple">${ico("trend")}</span>
    <h2>Ant Challenge</h2><span class="grow"></span><span class="muted">${fmt(h.total)} rounds</span>
    <b class="gold">Best · ${fmt(h.best)}</b></div>
    ${rounds.length ? `<table><thead><tr><th>Finished</th><th>Duration</th><th>Result</th><th>Score</th></tr></thead>
      <tbody>${rounds.map(r=>`<tr><td>${sampleTime(r.time)}</td><td>${durationLabel(r.seconds)}</td>
        <td>${esc(r.outcome)}</td><td class="gold">${fmt(r.score)}</td></tr>`).join("")}</tbody></table>
      <p class="muted">Last 20 runs · A dash means the game score was unavailable.</p>` :
      '<p class="muted">No rounds recorded yet.</p>'}
  </section>`;
}

function nightView(data) {
  const n = data?.night, prev = data?.prior;
  if (!n) return `<section class="panel muted">${detail ? "No overnight samples for this account yet. Recording runs from 22:00 to 08:00 local time." : "Loading…"}</section>`;
  const signed = value => (value>0 ? "+" : "") + fmt(value);
  const rate = row => row.seconds ? row.honey*3600/row.seconds : null;
  const pair = (label,value,cls="")=>`<div class="pair"><span>${esc(label)}</span><b class="${cls}">${esc(value)}</b></div>`;
  const tile = (title,value,cls)=>`<div><span class="muted">${title}</span><b class="${cls}">${esc(value)}</b></div>`;
  const keys = {Gather:"G", Convert:"C", Travel:"T", Combat:"B", Other:"O"};
  const activity = row=>ACT.map(([name,color])=>[name,color,Number(row.activity?.[keys[name]] || 0)]);
  const share = (row,key)=>row.seconds ? 100*(row.activity?.[key]||0)/row.seconds : 0;
  const bar = row=>`<div class="night-bar">${activity(row).map(([name,color,v])=>
    `<i title="${name} · ${durationLabel(v)}" style="background:${color};flex:${v}"></i>`).join("")}</div>`;
  const delta = prev && rate(prev)>0 ? 100*(rate(n)/rate(prev)-1) : null;
  const comparison = prev ? `<div class="night-previous">
    ${pair("Previous · "+prev.day,durationLabel(prev.seconds))}
    ${bar(prev)}
    ${pair("Previous honey / h",fmt(rate(prev)))}
    ${delta===null ? "" : pair("Hourly change",(delta>0?"+":"")+delta.toFixed(1)+"%",delta>=0?"mint":"gold")}
    ${pair("Gather change",(share(n,"G")-share(prev,"G")).toFixed(1)+" pp")}
    </div>` : `<p class="muted">Comparison appears after a second recorded night.</p>`;
  const bossRows = Object.entries(n.bosses||{}).sort((a,b)=>b[1].seconds-a[1].seconds);
  const fields = Object.entries(n.fields||{}).sort((a,b)=>(b[1].attempts||0)-(a[1].attempts||0));
  const table = (labels,rows)=>`<table><thead><tr>${labels.map(l=>`<th>${esc(l)}</th>`).join("")}</tr></thead>
    <tbody>${rows.map(row=>`<tr>${row.map(v=>`<td>${esc(v??0)}</td>`).join("")}</tr>`).join("")}</tbody></table>`;
  const sum = k=>fields.reduce((total,[,row])=>total+(row[k]||0),0);
  const routes = n.walk?.routes || {};
  const recovery = Math.round(sum("recoverySeconds") + (routes.seconds||0));
  const detailPanels = n.diagnostics ? `<section class="panel">
    <h2>Field movement</h2>
    ${pair("Gather + convert",(share(n,"G")+share(n,"C")).toFixed(1)+"%","mint")}
    ${pair("Movement recovery",durationLabel(recovery))}
    ${pair("Walk routes · recovered / failed",`${routes.recovered||0} / ${routes.failed||0}`)}
    <p class="muted">Recovery time is already included in activity totals.</p>
    ${fields.length ? table(["Field","Rerouted","Stalled","Recovered","Abandoned","Interrupted","Skipped drops"],
      fields.map(([field,m])=>[field,m.adjusted,m.attempts,m.recovered,m.abandoned,m.interrupted,m.skipped])) :
      '<p class="muted">No movement incidents or mob drops recorded.</p>'}
    <p class="muted">Mob drops that disappeared nearby · ${+sum("cleared")} total, ${+sum("retryCleared")} after ${+sum("retries")} retries</p>
  </section><div class="night-columns">
    <section class="panel"><h2>Combat</h2>
      ${pair("Boss kills",n.kills)}${pair("Player deaths",n.player?.all?.deaths||0)}
      ${bossRows.length ? table(["Target","Time","Kills","Deaths"],bossRows.map(([name,m])=>[name,durationLabel(Math.round(m.seconds||0)),m.kills,m.deaths])) : ""}
    </section>
    <section class="panel"><h2>Hive visits</h2>
      ${pair("Unchanged honey & pollen",durationLabel(n.flatConvert||0))}
      <p class="muted">Time in 10 s conversion samples with no balance change. Balloons can still be draining.</p>
      ${Object.entries(n.balloons||{}).map(([reason,m])=>pair("Balloon · "+reason,m.visits)).join("")}
    </section></div>` :
    `<section class="panel muted">This report predates field, balloon and combat details. The next night will include them.</section>`;
  return `<div class="stack night">
    <section class="panel night-top">
      <div class="row"><span class="purple">${ico("clock")}</span><h2>Night of ${esc(n.day)}</h2><span class="grow"></span>
        <span class="muted">${n.updated ? "Last sample · "+sampleTime(n.updated) : "22:00 – 08:00"}</span></div>
      <div class="night-metrics">${tile("Honey earned",fmt(n.honey),"gold")}${tile("Honey / h",fmt(rate(n)),"purple")}
        ${tile("Time recorded",durationLabel(n.seconds),"")}${tile("Rejoins",n.rejoins,"mint")}</div>
    </section>
    <div class="night-columns">
      <section class="panel"><h2>Time by activity</h2>${bar(n)}
        ${activity(n).map(([label,color,seconds])=>`<div class="pair"><span><i class="dot" style="color:${color}"></i> ${label}</span>
          <span>${durationLabel(seconds)} <b>${share(n,keys[label]).toFixed(1)}%</b></span></div>`).join("")}
        ${comparison}
      </section>
      <section class="panel"><h2>Inventory changes</h2>
        ${pair("Tickets · gained / spent",`+${fmt(n.earned)} / −${fmt(n.spent)}`,"gold")}
        ${[["MoonCharm","Moon Charms"],["Gumdrops","Gumdrops"],["Stinger","Stingers"]].map(([k,label])=>{
          const val=n.items?.[k];
          return pair(label,val==null?"—":signed(val),val>0?"mint":"");
        }).join("")}
        <p class="muted">Sampled changes include crafting and purchases.</p>
        <div class="night-previous"><h2>Run summary</h2>
          ${pair("Recovery attempts",n.attempts)}${pair("Skipped drops",n.skipped)}${pair("Boss kills",n.kills)}
          ${n.goal ? `<p class="muted">${esc(n.goal)}</p>` : ""}
        </div>
      </section>
    </div>${detailPanels}
  </div>`;
}

function sampleTime(t) {
  const d = new Date(t * 1000);
  return d.toLocaleString("en-GB", {day:"numeric", month:"short", hour:"2-digit", minute:"2-digit"});
}
function listOf(items) { return Array.isArray(items) ? items : []; }
function profileView(d, tab) {
  if (!d.profile) return `<section class="panel muted">${detail ? "Waiting for a hive snapshot. Run the latest Vesper script for a minute on this account." : "Loading…"}</section>`;
  const bees = listOf(d.profile.bees), items = listOf(d.profile.amulets);
  const title = tab === "Hive" ? `${bees.length} bees` : `${items.length} equipped`;
  return `<div class="row snapshot"><h2>${title}</h2><span class="grow"></span>
    <span class="muted">${d.profileTime ? "Snapshot · " + sampleTime(d.profileTime) : ""}</span></div>` +
    (tab === "Hive" ? hiveView(bees) : items.length ? `<div class="relics">${items.map(amuletCard).join("")}</div>` :
      `<section class="panel muted">No amulets equipped on this account.</section>`);
}

function modifier(m) {
  const labels = {
    ContainerSpace:"Capacity", ContainerSpaceMultiplier:"Capacity", BaseProductionRate:"Convert Rate",
    BeeAttackMultiplier:"Bee Attack", BeeAttack:"Bee Attack", GooAmount:"Goo", GooConversion:"Goo Conversion",
    PlayerMovespeed:"Move Speed", PollenBonus:"Pollen", PollenConversion:"Instant Conversion",
    TreatBondMultiplier:"Bond From Treats", BattleBondMultiplier:"Bond From Battle",
    CriticalChance:"Critical Chance", CriticalPower:"Critical Power", BeeAbilityRate:"Bee Ability Rate"
  };
  const key = m.kind || "Bonus", value = +m.value;
  const label = [m.color,m.field,m.tag,labels[key] || key.replace(/([a-z])([A-Z])/g,"$1 $2")].filter(Boolean).join(" ");
  const number = n => n.toLocaleString("en-US", {maximumFractionDigits:3});
  const flat = ["ContainerSpace","BeeAttack","PlayerMovespeed"].includes(key);
  const amount = m.op === "Mul" ? "×" + number(value) : flat ? (value >= 0 ? "+" : "") + number(value) :
    labels[key] || Math.abs(value) < 1 ? number(100 * value) + "%" : number(value);
  return `<div class="pair"><span>${esc(label)}</span><b class="mint">${amount}</b></div>`;
}
function amuletCard(a) {
  const icons = {
    "King Beetle":["#a7e690","M8 3l4 4 4-4M7 9h10M12 9v11M6 13L3 15m15-2 3 2M6 13a6 7 0 1 1 12 0 6 7 0 1 1-12 0"],
    Moon:["#ffe292","M16 3a9 9 0 1 0 5 13A9 9 0 0 1 16 3ZM18 7v4m-2-2h4"],
    Star:["#ffc776","M12 2l3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1Z"],
    Shell:["#8dddf4","M11 12a2 2 0 0 0 4 0 4 4 0 0 0-8 0 6 6 0 0 0 12 0 8 8 0 0 0-16 0q0 9 9 9h9l-3-5"],
    Ant:["#85eab9","M8 3l4 4 4-4M9 10 5 7M15 10l4-3M8 14l-4 3m12-3 4 3M9 9a3 3 0 1 0 6 0 3 3 0 1 0-6 0M8 16a4 4 0 1 0 8 0 4 4 0 1 0-8 0"],
    "Stick Bug":["#f892a3","M9 3l3 4 3-4M12 7v14M6 6l6 5 6-5M4 13l8-2 8 2M5 21l7-7 7 7"],
    Cog:["#f6ac80","M6 12a6 6 0 1 0 12 0 6 6 0 1 0-12 0M12 3v3m0 12v3M3 12h3m12 0h3M5 5l3 3m8 8 3 3M5 19l3-3m8-8 3-3M11 12h2"]
  };
  const [color,path] = Object.hasOwn(icons,a.kind) ? icons[a.kind] : icons.Star;
  const mods = listOf(a.mods);
  return `<section class="panel relic" style="--accent:${color}"><div class="row"><i>
    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="${path}"/></svg>
    </i><h2>${esc(a.name)}</h2></div>
    ${mods.filter(m=>m.ability).map(m=>`<div class="passive gold">★ ${esc(m.ability)}</div>`).join("")}
    ${mods.filter(m=>!m.ability).map(modifier).join("")}</section>`;
}

const faceUrls = new Map(), pendingFaces = new Set();
function loadFaces(bees) {
  const ids = [...new Set(bees.map(b=>b.face))].filter(id=>/^\d+$/.test(id) && !pendingFaces.has(id) && !(faceUrls.get(id)?.expires > Date.now()));
  if (!ids.length || !api?.bee_faces) return;
  ids.forEach(id=>pendingFaces.add(id));
  api.bee_faces(ids).then(urls=>{
    for (const id of ids) {
      faceUrls.set(id,{url:urls[id], expires:Date.now()+(urls[id]?3600000:30000)});
    }
    if (page === "account" && tab === "Hive") {
      document.querySelectorAll(".hcell[data-cell]").forEach(cell=>{
        const bee = detail?.profile?.bees?.[+cell.dataset.cell];
        if (bee && urls[bee.face]) cell.querySelector(".portrait-slot").innerHTML = beeFace(bee);
      });
    }
  }).catch(()=>{}).finally(()=>ids.forEach(id=>pendingFaces.delete(id)));
}
function beeFace(b) {
  const url = faceUrls.get(b.face)?.url;
  const abbr = `<span class="abbr">${esc(b.name.slice(0,3))}</span>`;
  if (!url) return abbr;
  const tint = /^[a-f\d]{6}$/i.test(b.tint) ? b.tint : "ffffff";
  const filter = `face-${+b.x}-${+b.y}`;
  const [r,g,blue] = tint.match(/../g).map(s=>parseInt(s,16)/255);
  // Apply the Roblox Decal.Color3 multiplier to the original texture, preserving alpha.
  return `<svg width="0" height="0" style="position:absolute"><filter id="${filter}" color-interpolation-filters="sRGB">
    <feColorMatrix values="${r} 0 0 0 0  0 ${g} 0 0 0  0 0 ${blue} 0 0  0 0 0 1 0"/></filter></svg>
    <img alt="" class="face" src="${esc(url)}" style="filter:url(#${filter})" onerror="this.hidden=true;this.nextElementSibling.hidden=false"><span hidden>${abbr}</span>`;
}
let hiveSelection = null;
function hiveView(bees) {
  loadFaces(bees);
  if (!bees.length) return `<section class="panel muted">No bees recorded yet.</section>`;
  const active = hiveSelection?.account === acc && bees.find(b => b.x === hiveSelection.x && b.y === hiveSelection.y) || bees[0];
  const counts = new Map();
  for (const b of bees) counts.set(b.name, (counts.get(b.name) || 0) + 1);
  const height = Math.max(...bees.map(b=>b.y + (b.x%2 ? 0 : .5)));
  const avg = bees.reduce((total,b)=>total + (+b.level || 0),0)/bees.length;
  const cells = bees.map((b,i)=>{
    const color = /^[a-f\d]{6}$/i.test(b.color) ? b.color : "ffcf52";
    const title = `${b.gifted ? "Gifted " : ""}${b.name} · Level ${b.level}${b.equip ? " · " + b.equip : ""}`;
    return `<button class="hcell ${b.gifted ? "gift" : ""}" data-cell="${i}" aria-pressed="${active===b}" aria-label="${esc(title)}" title="${esc(title)}"
      style="--plate:#${color};left:${18.75*(b.x-1)}%;bottom:${100*(b.y-1+(b.x%2 ? 0 : .5))/height}%">
      <span class="portrait-slot">${beeFace(b)}</span><b>${+b.level || "?"}</b>${b.equip ? "<i>◆</i>" : ""}</button>`;
  }).join("");
  return `<div class="hive-layout"><section class="panel comb"><div style="aspect-ratio:4/${height*.866}">${cells}</div></section>
    <div class="stack"><section class="panel"><div class="row"><h2>${esc(active.name)}</h2><span class="grow"></span><b class="purple">Lv. ${+active.level || "?"}</b></div>
    <div class="pair"><span>Column ${+active.x} · Row ${+active.y}</span><b class="gold">${active.gifted ? "★ Gifted" : "Regular"}</b></div>
    <div class="pair"><span>◆ Beequip</span><b>${esc(active.equip || "None")}</b></div>
    <div class="muted cell-help">Select a cell to inspect a bee.</div></section>
    <section class="panel"><div class="row"><h2>Composition</h2><span class="grow"></span><b class="gold">★ ${bees.filter(b=>b.gifted).length} gifted</b></div>
      <div class="pair"><span>${counts.size} species</span><span>Avg. level ${avg.toFixed(1)}</span></div>
      <div class="bee-list">${[...counts].sort((a,b)=>b[1]-a[1] || a[0].localeCompare(b[0])).map(([name,n])=>
        `<div class="pair ${name===active.name?"purple":""}"><span>${esc(name)}</span><b>${n}</b></div>`).join("")}</div></section></div></div>`;
}
$("#view").addEventListener("click", e=>{
  const button = e.target.closest("[data-cell]");
  if (!button || tab !== "Hive") return;
  const b = detail.profile.bees[+button.dataset.cell];
  hiveSelection = {account:acc,x:b.x,y:b.y};
  $("#tabBody").innerHTML = profileView(detail,tab);
  $(`[data-cell="${button.dataset.cell}"]`).focus({preventScroll:true});
});

function durationLabel(sec) {
  return [Math.floor(sec/3600), Math.floor(sec/60)%60, Math.floor(sec)%60].map(n=>String(n).padStart(2,"0")).join(":");
}
function activityRing(activity) {
  const total = ACT.reduce((s,[key])=>s+(activity[key]||0),0);
  if (!total) return "";
  let angle = 0;
  const colors = [], rows = [];
  for (const [k,color] of ACT) {
    if (!activity[k]) continue;
    const percent = 100*activity[k]/total;
    colors.push(`${color} ${angle}% ${angle+percent}%`);
    angle += percent;
    rows.push(`<div class="pair" title="${durationLabel(activity[k])}"><span><i class="dot" style="color:${color}"></i> ${k}</span><b>${Math.round(percent)}%</b></div>`);
  }
  return `<div class="row breakdown"><i style="background:conic-gradient(${colors.join(",")})"></i><div class="grow">${rows.join("")}</div></div>`;
}
function trace(c,values,limit,color,id) {
  const d = c.dashboard, paths = [];
  const x = t=>Math.max(0,1000*(t-c.t0)/(c.t1-c.t0)).toFixed(2);
  let segment = "", last;
  for (let i=0;i<values.length;i++) {
    const t = d.times[i], y = (99-97*Math.min(1,values[i]/limit)).toFixed(2);
    if (!i || t-last > d.width) {
      if (segment) paths.push(segment);
      segment = `M${x(t-d.width)},99`;
    }
    segment += ` V${y} H${x(t)}`;
    last = t;
  }
  if (segment) paths.push(segment);
  return `<svg class="trace" data-series="${id}" viewBox="0 0 1000 100" preserveAspectRatio="none">
    <defs><linearGradient id="t${id}" x2="0" y2="1"><stop stop-color="${color}" stop-opacity=".55"/><stop offset="1" stop-color="${color}" stop-opacity=".08"/></linearGradient></defs>
    <path d="${paths.map(s=>s+" V99Z").join("")}" fill="url(#t${id})"/>
    <path d="${paths.join("")}" stroke="${color}" stroke-width="1.45" stroke-linejoin="round" fill="none" vector-effect="non-scaling-stroke"/></svg>`;
}
function timeline(c,title,id,values,color,unit) {
  const top = Math.max(unit ? 100 : 1,...values);
  const ticks = [0,.25,.5,.75,1].map(f=>new Date((c.t0+f*(c.t1-c.t0))*1000).toLocaleTimeString("en-GB",{hour:"2-digit",minute:"2-digit"}));
  return `<section class="panel"><div class="row"><h2>${title}</h2><span class="grow"></span><b style="color:${color}">Peak ${fmt(Math.max(...values))}${unit}</b></div>
    <div class="scope"><div class="ticks">${[1,.5,0].map(f=>`<span>${fmt(top*f)}${unit}</span>`).join("")}</div>${trace(c,values,top,color,id)}</div>
    <div class="axis">${ticks.map(s=>`<span>${s}</span>`).join("")}</div></section>`;
}
function dashboardView(c) {
  const d=c.dashboard, s=d.session;
  const pair=(label,value)=>`<div class="pair"><span>${esc(label)}</span><b>${esc(value)}</b></div>`;
  const colors=["#9cb9ff","#70e2ae","#f0b1c8","#87dbfc","#d5a2ff","#a28bff","#ffc778"];
  const buffRows = d.buffs.map((b,i)=>`<div class="buff"><span>${esc(b.label)}</span><b>×${+b.current}</b>
    ${trace(c,b.values,b.max,colors[i%colors.length],i)}<b>${Math.round(b.uptime)}%</b></div>`).join("");
  const names=["Comforting","Motivating","Satisfying","Refreshing","Invigorating"];
  const nectar = d.nectars.map((n,i)=>`<div title="${names[i]}"><div class="nectar" style="--pct:${Math.min(100,n)}%;--accent:${colors[i]}"><b>${Math.round(n)}%</b></div>${names[i].slice(0,3).toUpperCase()}</div>`).join("");
  const planters=listOf(d.planters).map(p=>`${pair(p.type, Math.round(100*p.growth)+"%")}<span class="muted">${esc(p.field)}</span>
    <div class="growth"><i style="width:${Math.min(100,100*p.growth)}%"></i></div>`).join("");
  const pts=s.points.map(([t,h])=>`${200*(t-s.points[0][0])/Math.max(1,s.seconds)},${44-42*h/Math.max(1,s.earned)}`).join(" ");
  return `<div class="monitor"><div class="stack">
    ${timeline(c,"Honey / sec","rates",d.rates,"#ffce7e","")}
    ${timeline(c,"Backpack","bags",d.bags,"#78e1be","%")}
    <section class="panel"><div class="row"><h2>Buff uptime</h2><span class="grow"></span><small class="muted">Peak per ${+d.width}s</small></div>
      ${buffRows ? `<div class="buff muted"><span>Buff</span><span>Last</span><span>Stacks</span><span>Active</span></div>${buffRows}` : '<p class="muted">No buff samples recorded.</p>'}</section>
    </div><div class="stack">
    <section class="panel"><h2>Last ${+c.hours} h</h2><div class="metric gold">${fmt(c.earned)} <small>earned</small></div>
      ${pair("Hourly average",fmt(c.hourly))}${activityRing(c.activity)}</section>
    <section class="panel"><h2>Session</h2><div class="metric purple">${fmt(s.earned)} <small>earned</small></div>
      <svg class="trendline" viewBox="0 0 200 46" preserveAspectRatio="none"><polygon points="0,46 ${pts} 200,46" fill="#ad8dff29"/><polyline points="${pts}" stroke="#c0a6ff" stroke-width="1.5" fill="none"/></svg>
      ${pair("Current honey",fmt(c.honey))}${pair("Elapsed",durationLabel(s.seconds))}
      ${pair("Rejoins",c.rejoins)}${pair("Kills since load",s.kills)}${activityRing(s.activity)}</section>
    <section class="panel"><h2>Nectars</h2><div class="nectars">${nectar}</div></section>
    <section class="panel"><h2>Planters</h2>${planters || '<p class="muted">None recorded</p>'}</section>
    </div></div>`;
}
$("#view").addEventListener("pointermove", e=>{
  const svg=e.target.closest(".trace");
  if (!svg || !chart?.dashboard) return;
  const box=svg.getBoundingClientRect(), key=svg.dataset.series, d=chart.dashboard;
  const t=chart.t0+(chart.t1-chart.t0)*(e.clientX-box.left)/box.width;
  const i=d.times.findIndex(end=>t<=end && t>=end-d.width);
  const text=i<0 ? "No sample" : key==="rates" ? fmt(d.rates[i])+"/s" : key==="bags" ? Math.round(d.bags[i])+"%" : "×"+d.buffs[+key].values[i];
  svg.parentElement.title=sampleTime(i<0?t:d.times[i])+" · "+text;
});
