"use strict";
const assert = require("node:assert/strict");
const {create} = require("./intro.js");
function fixture(reduced = false) {
  let now = 0, sequence = 0;
  const timers = new Map(), frames = new Map(), listeners = new Map(), nodes = {};
  for (const id of ["intro","app","sky","ifill","icount","itext","skip"]) {
    nodes[id] = {style:{},textContent:"",attributes:{},classList:{add(){}},
      setAttribute(key,value){this.attributes[key]=value;},remove(){this.removed=true;}};
  }
  nodes.sky.clientWidth=1120; nodes.sky.clientHeight=760;
  nodes.sky.getContext=()=>({setTransform(){},clearRect(){},beginPath(){},arc(){},fill(){}});
  const doc = {hidden:false,querySelector:selector=>nodes[selector.slice(1)],
    addEventListener:(key,fn)=>listeners.set(key,fn), removeEventListener:key=>listeners.delete(key)};
  const win = {performance:{now:()=>now},devicePixelRatio:1,matchMedia:()=>({matches:reduced}),
    requestAnimationFrame:fn=>{frames.set(++sequence,fn); return sequence;},cancelAnimationFrame:id=>frames.delete(id),
    setTimeout:(fn,delay)=>{timers.set(++sequence,{fn,at:now+delay}); return sequence;},
    addEventListener:(key,fn)=>listeners.set(key,fn),removeEventListener:key=>listeners.delete(key)};
  let settings = 0;
  const intro = create({window:win,document:doc,openSettings:()=>settings++});
  function advance(ms) {
    now+=ms;
    for (const [id,timer] of [...timers]) if(timer.at<=now){timers.delete(id);timer.fn();}
  }
  return {intro,nodes,doc,frames,listeners,advance,settings:()=>settings};
}
{
  const f=fixture();
  assert.equal(f.nodes.app.inert,true);
  f.intro.pageReady(); f.intro.step({hasToken:true,bot:"online"});
  f.advance(1000); assert.equal(f.nodes.app.inert,true,"cached startup retains the reveal");
  f.advance(600); assert.equal(f.nodes.app.inert,false);
  assert.equal(f.nodes.icount.textContent,"100%");
  assert.equal(f.frames.size,0); assert.equal(f.listeners.size,0);
  f.advance(450); assert.equal(f.nodes.intro.removed,true);
}
{
  const f=fixture();
  f.nodes.skip.onclick();
  assert.equal(f.nodes.app.inert,true,"skip cannot unlock controls before account state");
  f.intro.step({hasToken:true,bot:"connecting"});
  assert.equal(f.nodes.app.inert,false); assert.equal(f.nodes.app.attributes["aria-busy"],"false");
  assert.notEqual(f.nodes.icount.textContent,"100%","skip does not invent successful completion");
}
{
  const f=fixture(true);
  assert.equal(f.frames.size,0,"reduced motion runs no canvas loop");
  f.intro.step({hasToken:false}); f.intro.step({hasToken:false});
  f.advance(1600); f.advance(0);
  assert.equal(f.settings(),1); assert.equal(f.nodes.app.inert,false); assert.equal(f.nodes.intro.removed,true);
}
{
  const f=fixture();
  f.doc.hidden=true; f.listeners.get("visibilitychange")(); assert.equal(f.frames.size,0);
  f.doc.hidden=false; f.listeners.get("visibilitychange")(); assert.equal(f.frames.size,1);
  f.advance(15000); f.intro.step({hasToken:true,bot:"connecting"}); f.advance(0);
  assert.equal(f.nodes.app.inert,false); assert.notEqual(f.nodes.icount.textContent,"100%");
  assert.equal(f.frames.size,0); assert.equal(f.listeners.size,0);
}
console.log("Desktop intro passed: passive startup, skip, real readiness, reduced motion, timeout and cleanup");
