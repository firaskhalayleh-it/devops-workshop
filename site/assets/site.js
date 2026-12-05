// DevOps workshop site: language switch, animated step diagrams, tabs and the container-yard demo.
// Plain JavaScript, no libraries. Without it the page still works: English, every step listed.
(function () {
  "use strict";

  const root = document.documentElement;
  const lang = () => root.lang;
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
  const SVGNS = "http://www.w3.org/2000/svg";

  // ---------- Language ----------
  function setLang(next) {
    root.lang = next;
    root.dir = next === "ar" ? "rtl" : "ltr";
    try { localStorage.setItem("lang", next); } catch (e) { /* private mode */ }
    const title = document.querySelector('meta[name="title-' + next + '"]');
    if (title) document.title = title.content;
    document.dispatchEvent(new Event("langchange"));
  }
  document.querySelectorAll(".lang-switch").forEach((btn) =>
    btn.addEventListener("click", () => setLang(lang() === "ar" ? "en" : "ar"))
  );
  setLang(lang()); // the head script already picked it; this syncs the title

  const words = {
    en: { step: (n, t) => "Step " + n + " of " + t, play: "Play", pause: "Pause", again: "Again", goto: (n) => "Go to step " + n },
    ar: { step: (n, t) => "الخطوة " + n + " من " + t, play: "تشغيل", pause: "إيقاف", again: "من الأول", goto: (n) => "روح للخطوة " + n },
  };
  const w = () => words[lang()] || words.en;

  // Small tween helper: calls fn(t) with t from 0 to 1, eased.
  const easeOut = (t) => 1 - Math.pow(1 - t, 3);
  const easeInOut = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
  function tween(ms, ease, fn) {
    return new Promise((done) => {
      if (reduceMotion.matches || ms <= 0) { fn(1); done(); return; }
      const start = performance.now();
      function frame(now) {
        const t = Math.min(1, (now - start) / ms);
        fn(ease(t));
        if (t < 1) requestAnimationFrame(frame); else done();
      }
      requestAnimationFrame(frame);
    });
  }
  const wait = (ms) => new Promise((r) => setTimeout(r, reduceMotion.matches ? Math.min(ms, 150) : ms));

  // ---------- Step diagrams ----------
  // <figure class="stepper"> holds an <svg> and <ol class="captions">, one <li> per step.
  //   data-steps="2-4" (or "3", "2,5", "3-")  the part is shown only in those steps
  //   data-now="3"                             the part is marked "look here" in those steps
  //   data-draw                                a path that draws itself when it appears
  //   data-flow="2-"                           requests (dots) travel along this path in those steps
  //     data-flow-kind="ok|bad|k8s|now"        dot colour (default: ink)
  //     data-flow-bad="0.25"                   share of dots that are errors (red)
  //     data-flow-every="900"                  ms between dots
  function inSteps(spec, n) {
    return spec.split(",").some((part) => {
      const [a, b] = part.split("-");
      const from = parseInt(a, 10);
      const to = b === undefined ? from : b === "" ? Infinity : parseInt(b, 10);
      return n >= from && n <= to;
    });
  }

  function icon(name) {
    const svg = document.createElementNS(SVGNS, "svg");
    svg.setAttribute("viewBox", "0 0 24 24");
    svg.setAttribute("aria-hidden", "true");
    svg.classList.add("btn-icon");
    const use = document.createElementNS(SVGNS, "use");
    use.setAttribute("href", "assets/sprite.svg#i-" + name);
    svg.appendChild(use);
    return svg;
  }

  const steppers = [];
  let running = false;   // the flow animation loop
  let lastFrame = 0;

  document.querySelectorAll(".stepper").forEach((fig) => {
    const svg = fig.querySelector(".stage svg");
    const captions = fig.querySelectorAll(".captions li");
    const total = captions.length;
    const back = fig.querySelector("[data-back]");
    const next = fig.querySelector("[data-next]");
    const count = fig.querySelector(".count");
    const dots = fig.querySelector(".dots");
    const buttons = fig.querySelector(".buttons");
    let step = 1;
    let timer = null;

    // Play button, added here so every page gets it.
    const play = document.createElement("button");
    play.type = "button";
    play.className = "btn play";
    const playLabel = document.createElement("span");
    play.append(icon("play"), playLabel);
    buttons.prepend(play);

    // Dots become buttons that jump to a step.
    const dotButtons = [];
    if (dots) {
      dots.removeAttribute("aria-hidden");
      dots.removeAttribute("style");
      for (let i = 1; i <= total; i++) {
        const d = document.createElement("button");
        d.type = "button";
        d.addEventListener("click", () => { stop(); go(i); });
        dots.appendChild(d);
        dotButtons.push(d);
      }
    }
    const captionList = fig.querySelector(".captions");
    if (captionList) captionList.setAttribute("aria-live", "polite");

    // Paths that draw themselves: remember their length once.
    fig.querySelectorAll("[data-draw]").forEach((p) => {
      const len = p.getTotalLength ? p.getTotalLength() : 0;
      p.style.setProperty("--len", len.toFixed(1));
    });

    // Flow paths and a layer for their dots.
    const flows = [...fig.querySelectorAll("[data-flow]")].map((path) => ({
      path,
      len: path.getTotalLength(),
      kind: path.dataset.flowKind || "",
      bad: parseFloat(path.dataset.flowBad || "0"),
      every: parseInt(path.dataset.flowEvery || "900", 10),
      speed: parseFloat(path.dataset.flowSpeed || "150"),
      last: 0,
      seq: 0,
      dots: [],
    }));
    let layer = null;
    if (flows.length && svg) {
      layer = document.createElementNS(SVGNS, "g");
      layer.setAttribute("class", "flow-dots");
      layer.setAttribute("aria-hidden", "true");
      svg.appendChild(layer);
    }

    function setPlayLabel() {
      const playing = timer !== null;
      const atEnd = step === total;
      play.querySelector("use").setAttribute("href", "assets/sprite.svg#i-" + (playing ? "pause" : atEnd ? "replay" : "play"));
      playLabel.textContent = playing ? w().pause : atEnd ? w().again : w().play;
      play.setAttribute("aria-pressed", playing ? "true" : "false");
    }

    function render(animate) {
      fig.classList.toggle("is-instant", !animate);
      captions.forEach((li, i) => li.classList.toggle("is-current", i + 1 === step));
      fig.querySelectorAll("[data-steps]").forEach((el) => {
        const show = inSteps(el.dataset.steps, step);
        const wasHidden = el.classList.contains("is-hidden");
        el.classList.toggle("is-hidden", !show);
        if (show && wasHidden && animate) {
          // restart the draw-on for paths that just appeared
          const draws = el.matches("[data-draw]") ? [el] : [...el.querySelectorAll("[data-draw]")];
          draws.forEach((p) => { p.classList.remove("is-drawn"); void p.getBoundingClientRect(); p.classList.add("is-drawn"); });
        }
      });
      fig.querySelectorAll("[data-now]").forEach((el) =>
        el.classList.toggle("is-now", inSteps(el.dataset.now, step))
      );
      dotButtons.forEach((d, i) => {
        d.className = i + 1 < step ? "on" : i + 1 === step ? "now" : "";
        d.setAttribute("aria-label", w().goto(i + 1));
        if (i + 1 === step) d.setAttribute("aria-current", "step"); else d.removeAttribute("aria-current");
      });
      if (count) count.textContent = w().step(step, total);
      back.disabled = step === 1;
      next.disabled = step === total;
      flows.forEach((f) => {
        f.active = inSteps(f.path.dataset.flow, step) && !f.path.closest(".is-hidden");
        if (!f.active) { f.dots.forEach((d) => d.el.remove()); f.dots = []; }
      });
      setPlayLabel();
      wake();
      follow(animate);
    }
    // On a narrow screen the picture scrolls sideways: keep the "look here" part in view.
    const stage = fig.querySelector(".stage");
    function follow(animate) {
      if (!stage || stage.scrollWidth <= stage.clientWidth + 4) return;
      const target = [...fig.querySelectorAll(".is-now")].find((el) => !el.closest(".is-hidden"));
      if (!target) return;
      const box = target.getBoundingClientRect();
      const frame = stage.getBoundingClientRect();
      const left = stage.scrollLeft + box.left + box.width / 2 - frame.left - frame.width / 2;
      stage.scrollTo({ left, behavior: animate && !reduceMotion.matches ? "smooth" : "auto" });
    }
    fig.stepperRender = () => render(false);

    function go(n) {
      step = Math.max(1, Math.min(total, n));
      render(true);
    }
    function dwell() {
      const text = captions[step - 1].querySelector('[data-lang="' + lang() + '"]') || captions[step - 1];
      const chars = text.textContent.trim().length;
      return Math.max(3800, Math.min(9000, 2000 + chars * 40));
    }
    function tick() {
      if (step < total) {
        go(step + 1);
        timer = setTimeout(tick, dwell());
        if (step === total) { clearTimeout(timer); timer = null; }
      } else { timer = null; }
      setPlayLabel();
    }
    function stop() { if (timer) { clearTimeout(timer); timer = null; setPlayLabel(); } }
    function start() {
      if (step === total) go(1);
      timer = setTimeout(tick, dwell());
      setPlayLabel();
    }
    play.addEventListener("click", () => (timer ? stop() : start()));
    back.addEventListener("click", () => { stop(); if (step > 1) go(step - 1); });
    next.addEventListener("click", () => { stop(); if (step < total) go(step + 1); });
    fig.addEventListener("keydown", (e) => {
      if (e.target.closest("button")) return;
      const forward = lang() === "ar" ? "ArrowLeft" : "ArrowRight";
      const backward = lang() === "ar" ? "ArrowRight" : "ArrowLeft";
      if (e.key === forward && step < total) { stop(); go(step + 1); e.preventDefault(); }
      if (e.key === backward && step > 1) { stop(); go(step - 1); e.preventDefault(); }
      if (e.key === "Home") { stop(); go(1); e.preventDefault(); }
      if (e.key === "End") { stop(); go(total); e.preventDefault(); }
    });
    document.addEventListener("langchange", () => render(false));

    const s = { fig, flows, layer, visible: false };
    steppers.push(s);
    render(false);
  });

  // One animation loop for every flow on the page. It runs only while a diagram with
  // active flows is on screen, the tab is visible and the reader has not asked for less motion.
  function anyFlowing() {
    return !reduceMotion.matches && !document.hidden &&
      steppers.some((s) => s.visible && s.flows.some((f) => f.active));
  }
  function wake() {
    if (!running && anyFlowing()) { running = true; requestAnimationFrame(loop); }
  }
  function loop(now) {
    const dt = lastFrame ? Math.min(64, now - lastFrame) : 16;
    lastFrame = now;
    steppers.forEach((s) => {
      if (!s.visible) return;
      s.flows.forEach((f) => {
        if (!f.active) return;
        if (now - f.last > f.every) {
          f.last = now;
          f.seq += 1;
          // errors are spread evenly, so "1 in 4" really looks like 1 in 4
          const bad = f.bad > 0 && Math.floor(f.seq * f.bad) !== Math.floor((f.seq - 1) * f.bad);
          const el = document.createElementNS(SVGNS, "circle");
          el.setAttribute("r", "5");
          el.setAttribute("class", "flow-dot " + (bad ? "bad" : f.kind));
          s.layer.appendChild(el);
          f.dots.push({ el, at: 0, bad });
        }
        f.dots = f.dots.filter((d) => {
          d.at += (f.speed * dt) / 1000;
          if (d.at >= f.len) { d.el.remove(); return false; }
          const p = f.path.getPointAtLength(d.at);
          d.el.setAttribute("cx", p.x.toFixed(1));
          d.el.setAttribute("cy", p.y.toFixed(1));
          const edge = Math.min(d.at, f.len - d.at);
          d.el.style.opacity = Math.min(1, edge / 18).toFixed(2);
          return true;
        });
      });
    });
    if (anyFlowing()) requestAnimationFrame(loop);
    else { running = false; lastFrame = 0; }
  }
  if ("IntersectionObserver" in window) {
    const io = new IntersectionObserver((entries) => {
      entries.forEach((e) => {
        const s = steppers.find((x) => x.fig === e.target);
        if (s) s.visible = e.isIntersecting;
      });
      wake();
    }, { rootMargin: "80px" });
    steppers.forEach((s) => io.observe(s.fig));
  } else {
    steppers.forEach((s) => { s.visible = true; });
  }
  document.addEventListener("visibilitychange", wake);
  reduceMotion.addEventListener && reduceMotion.addEventListener("change", wake);

  // ---------- "More details" folds ----------
  // A picture inside a closed fold has no size yet, so measure its paths again when the fold opens.
  document.querySelectorAll("details.more").forEach((d) => {
    d.addEventListener("toggle", () => {
      if (!d.open) return;
      d.querySelectorAll(".stepper").forEach((fig) => {
        fig.querySelectorAll("[data-draw]").forEach((p) => p.style.setProperty("--len", p.getTotalLength().toFixed(1)));
        const s = steppers.find((x) => x.fig === fig);
        if (s) s.flows.forEach((f) => { f.len = f.path.getTotalLength(); });
      });
      wake();
    });
  });
  // A link to something inside a closed fold opens the fold first.
  function reveal(hash) {
    if (!hash || hash.length < 2) return;
    let target = null;
    try { target = document.querySelector(hash); } catch (e) { return; }
    if (!target) return;
    const fold = target.matches("details.more") ? target : target.closest("details.more");
    if (fold && !fold.open) { fold.open = true; target.scrollIntoView(); }
  }
  window.addEventListener("hashchange", () => reveal(location.hash));
  reveal(location.hash);

  // ---------- Tabs ----------
  document.querySelectorAll(".tabs").forEach((box) => {
    const tabs = [...box.querySelectorAll('[role="tab"]')];
    function select(tab, focus) {
      tabs.forEach((t) => {
        const on = t === tab;
        t.setAttribute("aria-selected", on);
        t.tabIndex = on ? 0 : -1;
        document.getElementById(t.getAttribute("aria-controls")).hidden = !on;
      });
      if (focus) tab.focus();
    }
    tabs.forEach((t, i) => {
      t.addEventListener("click", () => select(t));
      t.addEventListener("keydown", (e) => {
        const fwd = lang() === "ar" ? "ArrowLeft" : "ArrowRight";
        const bwd = lang() === "ar" ? "ArrowRight" : "ArrowLeft";
        if (e.key === fwd) select(tabs[(i + 1) % tabs.length], true);
        if (e.key === bwd) select(tabs[(i - 1 + tabs.length) % tabs.length], true);
      });
    });
    // Open the tab for this computer first.
    const ua = navigator.userAgent;
    const guess = /Windows/.test(ua) ? "win" : /Mac/.test(ua) ? "mac" : /Linux/.test(ua) ? "linux" : null;
    const match = guess && box.querySelector('[role="tab"][data-os="' + guess + '"]');
    select(match || tabs[0]);
  });

  // ---------- The container yard on the home page ----------
  // A crane (the ReplicaSet) keeps 3 pods on the dock. Delete one, and the crane brings a new one.
  const yard = document.querySelector("[data-yard]");
  if (yard) {
    const rs = yard.dataset.rs;
    const button = yard.querySelector("[data-delete]");
    const log = yard.querySelector(".log");
    const trolley = yard.querySelector(".trolley");
    const cable = yard.querySelector(".cable");
    const hook = yard.querySelector(".hook");
    const load = yard.querySelector(".load");
    const counter = yard.querySelector(".counter");
    const counterText = yard.querySelectorAll(".counter-num");
    const slots = [...yard.querySelectorAll(".slot")];
    const PARK = parseFloat(trolley.dataset.park);
    const TOP = parseFloat(cable.dataset.top);
    const GROUND = parseFloat(cable.dataset.ground);
    const say = {
      en: {
        idle: "Press the button. You play the problem, the ReplicaSet fixes it.",
        deleted: (n) => "You deleted " + n + ". Now there are 2 pods, but the ReplicaSet wants 3.",
        coming: "The ReplicaSet sees the difference and brings a new pod.",
        made: (n) => "New pod: " + n + ". Same owner, new name. 3 of 3 again.",
      },
      ar: {
        idle: "اضغط الزر. إنت بتعمل المشكلة، والـ\u00a0ReplicaSet بيصلّحها.",
        deleted: (n) => "حذفت " + n + ". صار في \u20662\u00a0pods\u2069 بس، والـ ReplicaSet بدّه 3.",
        coming: "الـ ReplicaSet شاف الفرق، وجايب pod جديد.",
        made: (n) => "الـ pod الجديد: " + n + ". نفس الـ owner، بس الاسم جديد. رجعوا 3 من 3.",
      },
    };
    let last = ["idle"];
    const show = (key, name) => { last = [key, name]; const m = say[lang()][key]; log.textContent = typeof m === "function" ? m(name) : m; };
    document.addEventListener("langchange", () => show(last[0], last[1]));
    show("idle");

    const randomSuffix = () => {
      const chars = "bcdfghjklmnpqrstvwxz2456789";
      let s = "";
      for (let i = 0; i < 5; i++) s += chars[Math.floor(Math.random() * chars.length)];
      return s;
    };
    const setCount = (n) => {
      counterText.forEach((t) => { t.textContent = n + " / 3"; });
      counter.classList.toggle("is-short", n < 3);
    };
    let trolleyX = PARK;
    const moveTrolley = (x) => { trolleyX = x; trolley.setAttribute("transform", "translate(" + x.toFixed(1) + " 0)"); };
    const setRope = (y) => {
      cable.setAttribute("y2", y.toFixed(1));
      hook.setAttribute("transform", "translate(0 " + y.toFixed(1) + ")");
    };
    moveTrolley(PARK);
    setRope(TOP);

    button.addEventListener("click", async () => {
      const alive = slots.filter((s) => !s.classList.contains("is-empty"));
      if (alive.length < 3) return;
      button.disabled = true;
      const slot = alive[Math.floor(Math.random() * alive.length)];
      const pod = slot.querySelector(".slot-pod");
      const label = slot.querySelector(".slot-name");
      const oldName = rs + "-" + label.textContent.replace(/^-/, "");

      // 1. The pod is deleted: it turns red and fades out.
      pod.classList.add("is-dying");
      await wait(450);
      slot.classList.add("is-empty");
      setCount(2);
      show("deleted", oldName);
      await wait(1100);

      // 2. The crane moves over the empty place with a new pod.
      show("coming");
      const x = parseFloat(slot.dataset.x);
      load.classList.add("is-on");
      const from = trolleyX;
      await tween(900, easeInOut, (t) => moveTrolley(from + (x - from) * t));
      await tween(1000, easeOut, (t) => setRope(TOP + (GROUND - TOP) * t));

      // 3. The new pod lands; it gets a new name and the same owner.
      const suffix = randomSuffix();
      pod.classList.remove("is-dying");
      pod.classList.add("is-new");
      label.textContent = "-" + suffix;
      slot.classList.remove("is-empty");
      load.classList.remove("is-on");
      setCount(3);
      show("made", rs + "-" + suffix);
      await tween(700, easeOut, (t) => setRope(GROUND + (TOP - GROUND) * t));
      await tween(800, easeInOut, (t) => moveTrolley(x + (PARK - x) * t));
      button.disabled = false;
    });
  }
})();
