/* Cosmetic startup only. Skipping never enables controls before the first state arrives. */
(function (root) {
  "use strict";
  function create(options = {}) {
    const win = options.window || root, doc = options.document || win.document;
    const el = doc.querySelector("#intro"), app = doc.querySelector("#app"), canvas = doc.querySelector("#sky");
    const fill = doc.querySelector("#ifill"), count = doc.querySelector("#icount"), text = doc.querySelector("#itext");
    const context = canvas.getContext("2d"), reduced = !!win.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
    const began = win.performance.now(), specks = Array.from({length:55}, () => ({x:Math.random(),y:Math.random(),r:.4+Math.random(),phase:Math.random()*7}));
    let width = 0, height = 0, raf = 0, progress = 0, hidden = false, dataReady = false, closing = false, lastFrame = -Infinity;
    function controls() { app.inert = !hidden || !dataReady; app.setAttribute("aria-busy", String(!dataReady)); }
    function set(value, label) {
      progress = Math.max(progress, value);
      fill.style.width = progress * 100 + "%"; count.textContent = Math.round(progress * 100) + "%";
      if (label) text.textContent = label;
    }
    function size() {
      const ratio = Math.min(win.devicePixelRatio || 1, 2);
      width = canvas.clientWidth; height = canvas.clientHeight;
      canvas.width = width * ratio; canvas.height = height * ratio;
      context?.setTransform(ratio,0,0,ratio,0,0);
    }
    function frame(now) {
      raf = 0;
      if (hidden || doc.hidden || reduced || !context) return;
      if (now - lastFrame >= 50) {
        lastFrame = now; context.clearRect(0,0,width,height);
        for (const s of specks) {
          context.globalAlpha = .2 + .35 * (1 + Math.sin(now/1800+s.phase))/2;
          context.fillStyle = "#f0eff7"; context.beginPath(); context.arc(s.x*width,s.y*height,s.r,0,Math.PI*2); context.fill();
        }
        context.globalAlpha = 1;
      }
      raf = win.requestAnimationFrame(frame);
    }
    function visibility() {
      if (raf) win.cancelAnimationFrame(raf);
      raf = 0;
      if (!hidden && !doc.hidden && !reduced && context) raf = win.requestAnimationFrame(frame);
    }
    function hide() {
      if (hidden) return;
      hidden = true; controls(); el.classList.add("gone");
      if (raf) win.cancelAnimationFrame(raf);
      raf = 0;
      win.removeEventListener("resize", size); doc.removeEventListener("visibilitychange", visibility);
      win.setTimeout(() => el.remove(), reduced ? 0 : 450);
    }
    function finish(ready) {
      if (hidden || closing) return;
      closing = true;
      if (ready) set(1, "Ready");
      win.setTimeout(hide, ready ? Math.max(250,1600-(win.performance.now()-began)) : 0);
    }
    controls(); size(); el.classList.add("play"); visibility();
    win.addEventListener("resize", size); doc.addEventListener("visibilitychange", visibility);
    doc.querySelector("#skip").onclick = () => hide();
    set(.12, "Starting Astra Hub…");
    return {
      pageReady() { if (!hidden) set(.3,"Reading accounts…"); },
      step(state) {
        dataReady = true; controls();
        if (hidden || closing) return;
        set(.55,"Reading accounts…");
        const waited = win.performance.now()-began;
        if (!state.hasToken) { options.openSettings?.(); finish(true); return; }
        if (state.bot === "online") { finish(true); return; }
        if (state.bot === "connecting") set(.78,"Connecting to Discord…");
        if (state.bot === "stopped" && waited > 3500) { finish(true); return; }
        if (waited > 14000) { text.textContent = "Discord is taking longer — opening the Hub"; finish(false); }
      }
    };
  }
  if (typeof module !== "undefined" && module.exports) module.exports = {create};
  else root.AstraIntro = {create};
})(globalThis);
