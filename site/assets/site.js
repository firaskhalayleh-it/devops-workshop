// DevOps workshop site: language switch, step diagrams, tabs and the "delete a pod" demo.
// Plain JavaScript, no libraries. The page also works without it (English, all steps listed).
(function () {
  "use strict";

  const root = document.documentElement;
  const lang = () => root.lang;

  // ---------- Language ----------
  function setLang(next) {
    root.lang = next;
    root.dir = next === "ar" ? "rtl" : "ltr";
    try { localStorage.setItem("lang", next); } catch (e) { /* private mode */ }
    const title = document.querySelector('meta[name="title-' + next + '"]');
    if (title) document.title = title.content;
    document.querySelectorAll(".stepper").forEach((s) => s.stepperRender && s.stepperRender());
    document.dispatchEvent(new Event("langchange"));
  }
  document.querySelectorAll(".lang-switch").forEach((btn) =>
    btn.addEventListener("click", () => setLang(lang() === "ar" ? "en" : "ar"))
  );
  setLang(lang()); // the head script already picked it; this syncs the title

  // ---------- Step diagrams ----------
  // <figure class="stepper"> holds an <svg> and <ol class="captions">, one <li> per step.
  // An SVG part with data-steps="2-4" (or "3", "2,5", "3-") is visible only in those steps.
  // An SVG part with data-now="3" is marked as "look here" in those steps.
  function inSteps(spec, n) {
    return spec.split(",").some((part) => {
      const [a, b] = part.split("-");
      const from = parseInt(a, 10);
      const to = b === undefined ? from : b === "" ? Infinity : parseInt(b, 10);
      return n >= from && n <= to;
    });
  }

  document.querySelectorAll(".stepper").forEach((fig) => {
    const captions = fig.querySelectorAll(".captions li");
    const total = captions.length;
    const back = fig.querySelector("[data-back]");
    const next = fig.querySelector("[data-next]");
    const count = fig.querySelector(".count");
    const dots = fig.querySelector(".dots");
    let step = 1;

    if (dots) for (let i = 0; i < total; i++) dots.appendChild(document.createElement("span"));

    function render() {
      captions.forEach((li, i) => li.classList.toggle("is-current", i + 1 === step));
      fig.querySelectorAll("[data-steps]").forEach((el) =>
        el.classList.toggle("is-hidden", !inSteps(el.dataset.steps, step))
      );
      fig.querySelectorAll("[data-now]").forEach((el) =>
        el.classList.toggle("is-now", inSteps(el.dataset.now, step))
      );
      if (dots) [...dots.children].forEach((d, i) => {
        d.className = i + 1 < step ? "on" : i + 1 === step ? "now" : "";
      });
      if (count) count.textContent = lang() === "ar" ? "الخطوة " + step + " من " + total : "Step " + step + " of " + total;
      back.disabled = step === 1;
      next.disabled = step === total;
    }
    fig.stepperRender = render;

    back.addEventListener("click", () => { if (step > 1) { step--; render(); } });
    next.addEventListener("click", () => { if (step < total) { step++; render(); } });
    fig.addEventListener("keydown", (e) => {
      const forward = lang() === "ar" ? "ArrowLeft" : "ArrowRight";
      const backward = lang() === "ar" ? "ArrowRight" : "ArrowLeft";
      if (e.key === forward && step < total) { step++; render(); }
      if (e.key === backward && step > 1) { step--; render(); }
    });
    render();
  });

  // ---------- Tabs ----------
  document.querySelectorAll(".tabs").forEach((box) => {
    const tabs = box.querySelectorAll('[role="tab"]');
    function select(tab) {
      tabs.forEach((t) => {
        const on = t === tab;
        t.setAttribute("aria-selected", on);
        t.tabIndex = on ? 0 : -1;
        document.getElementById(t.getAttribute("aria-controls")).hidden = !on;
      });
    }
    tabs.forEach((t) => t.addEventListener("click", () => select(t)));
    // Open the tab for this computer first.
    const ua = navigator.userAgent;
    const guess = /Windows/.test(ua) ? "win" : /Mac/.test(ua) ? "mac" : /Linux/.test(ua) ? "linux" : null;
    const match = guess && box.querySelector('[role="tab"][data-os="' + guess + '"]');
    select(match || tabs[0]);
  });

  // ---------- "Delete a pod" on the home page ----------
  const demo = document.querySelector("[data-pod-demo]");
  if (demo) {
    const list = demo.querySelector(".pods");
    const log = demo.querySelector(".log");
    const button = demo.querySelector("[data-delete]");
    const rs = demo.dataset.rs;
    const say = {
      en: {
        deleted: (n) => "You deleted " + n + ". The ReplicaSet now sees 2 pods, but it wants 3.",
        made: (n) => "The ReplicaSet made a new pod: " + n + ". Its owner is the same ReplicaSet.",
      },
      ar: {
        deleted: (n) => "حذفت " + n + ". الآن يرى الـ ReplicaSet بودين فقط، لكنه يريد 3.",
        made: (n) => "صنع الـ ReplicaSet بوداً جديداً: " + n + ". مالكه هو نفس الـ ReplicaSet.",
      },
    };
    let last = null; // the last message, so it can be shown again in the other language
    const show = (key, name) => { last = [key, name]; log.textContent = say[lang()][key](name); };
    document.addEventListener("langchange", () => { if (last) show(last[0], last[1]); });
    const randomSuffix = () => {
      const chars = "bcdfghjklmnpqrstvwxz2456789";
      let s = "";
      for (let i = 0; i < 5; i++) s += chars[Math.floor(Math.random() * chars.length)];
      return s;
    };

    button.addEventListener("click", () => {
      const alive = list.querySelector(".pod-chip:not(.gone)");
      if (!alive) return;
      button.disabled = true;
      list.querySelectorAll(".gone").forEach((g) => g.remove());
      alive.classList.add("gone");
      show("deleted", alive.textContent);
      setTimeout(() => {
        const name = rs + "-" + randomSuffix();
        const chip = document.createElement("span");
        chip.className = "pod-chip fresh pod-anim";
        chip.textContent = name;
        list.appendChild(chip);
        show("made", name);
        button.disabled = false;
      }, 1400);
    });
  }
})();
