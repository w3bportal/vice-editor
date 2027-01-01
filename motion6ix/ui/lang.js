// Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
// Shows this page in the player's language. The page and its scripts stay in English: every text that comes on the page is looked
// up in words/<language>.json by its English, also with values in it ("You got {amount}."). What isn't in there stays English.
// Made by tools/lang/build.py, the same in every page: change it there. T("text") is for a script that puts a text together itself;
// an element with data-raw keeps its text (what players wrote).
(() => {
  const SKIP = "script,style,kbd,textarea,[contenteditable],[data-raw]", TITLES = ["title", "placeholder", "aria-label", "alt"];
  let words = null, shapes = null, code = "en", cache = new Map();
  const mine = new WeakMap(); // a text or an element -> what it said in English, and what we made of it
  const tidy = (t) => t.replace(/\s+/g, " ").trim();
  const quote = (t) => t.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  function shape(en, to) {
    const names = [], plain = en.replace(/\{\w+\}/g, "");
    const letters = plain.replace(/[^\p{L}]/gu, "").length, few = letters < 3; // "{n} of {n}": between numbers only
    if (letters < 2) return null;
    const re = en.split(/(\{\w+\})/).map((p) => (/^\{\w+\}$/.test(p) ? (names.push(p), few ? "([\\d.,$]+)" : "(.+?)") : quote(p))).join("");
    return { re: new RegExp(`^${re}$`, "su"), names, to, first: en[0] === "{" ? "" : en[0], size: plain.length };
  }
  function learn(list) {
    words = new Map(); shapes = new Map(); cache = new Map();
    for (const [en, to] of Object.entries(list)) {
      const key = tidy(en);
      if (!/\{\w+\}/.test(key)) { words.set(key, to); continue; }
      const s = shape(key, to);
      if (s) shapes.set(s.first, [...(shapes.get(s.first) ?? []), s]);
    }
    for (const l of shapes.values()) l.sort((a, b) => b.size - a.size);
  }
  function find(t) {
    const exact = words.get(t);
    if (exact !== undefined) return exact;
    for (const s of [...(shapes.get(t[0]) ?? []), ...(shapes.get("") ?? [])]) {
      const m = s.re.exec(t);
      if (!m) continue;
      const got = {};
      s.names.forEach((n, i) => { got[n] = words.get(m[i + 1]) ?? m[i + 1]; });
      return s.to.replace(/\{\w+\}/g, (n) => got[n] ?? n);
    }
    // A gesture's name is made of words of its own: "Phone, smoking 2".
    const made = words.has("emote:phone") && /^(.+?)( \d+)?$/su.exec(t);
    if (made) {
      const got = made[1].split(", ").map((p, i) => words.get("emote:" + p) ?? (i ? undefined : words.get("emote:" + p[0].toLowerCase() + p.slice(1))));
      if (!got.includes(undefined)) { const all = got.join(", ") + (made[2] ?? ""); return all[0].toUpperCase() + all.slice(1); }
    }
    for (const by of [" · ", " | ", "\n"]) if (t.includes(by)) return t.split(by).map((p) => find(p.trim()) ?? p).join(by);
    const end = /^(.+?)(\s?[:.!…]|\s?\(\d+\))$/su.exec(t), base = end && words.get(end[1]);
    return base ? base + end[2] : undefined;
  }
  function T(text) {
    if (!words || typeof text !== "string" || !/\p{L}{2}/u.test(text)) return text;
    let to = cache.get(text);
    if (to === undefined) {
      const found = find(text.includes("\n") ? text.trim() : tidy(text)) ?? find(tidy(text));
      to = found === undefined ? text : /^\s*/.exec(text)[0] + found + /\s*$/.exec(text)[0];
      if (cache.size > 4000) cache.clear();
      cache.set(text, to);
    }
    return to;
  }
  window.T = T;
  function text(n) {
    const was = mine.get(n), en = was && was.to === n.data ? was.en : n.data, to = T(en);
    if (to !== en || was) mine.set(n, { en, to });
    if (to !== n.data) n.data = to;
  }
  function title(el, name) {
    if (!el.hasAttribute(name)) return;
    const all = mine.get(el) ?? {}, now = el.getAttribute(name), was = all[name], en = was && was.to === now ? was.en : now, to = T(en);
    if (to !== en || was) mine.set(el, { ...all, [name]: { en, to } });
    if (to !== now) el.setAttribute(name, to);
  }
  function under(root) {
    if (root.nodeType === 3) { if (root.parentElement && !root.parentElement.closest(SKIP)) text(root); return; }
    if (root.nodeType !== 1) return;
    const raw = !!root.closest("script,style,[data-raw]");
    if (raw) return;
    for (const el of [root, ...root.querySelectorAll("[title],[placeholder],[aria-label],[alt]")]) if (!el.closest("[data-raw]")) TITLES.forEach((a) => title(el, a));
    const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    for (let n; (n = walk.nextNode());) if (!n.parentElement?.closest(SKIP)) text(n);
  }
  const watch = new MutationObserver((list) => {
    for (const m of list) {
      if (m.type === "childList") m.addedNodes.forEach(under);
      else if (m.type === "characterData") under(m.target);
      else if (!m.target.closest("[data-raw]")) title(m.target, m.attributeName);
    }
    watch.takeRecords(); // our own changes
  });
  async function speak(to) {
    if (to === code || typeof to !== "string" || !/^[a-z]{2}$/.test(to)) return;
    code = to;
    let list = null;
    try { if (to !== "en") list = await (await fetch(`words/${to}.json`)).json(); } catch { list = null; }
    if (code !== to) return;
    if (list) learn(list); else { words = shapes = null; cache.clear(); }
    document.documentElement.lang = list ? to : "en";
    under(document.documentElement);
    watch.disconnect();
    if (list) watch.observe(document.documentElement, { childList: true, characterData: true, subtree: true, attributes: true, attributeFilter: TITLES });
    dispatchEvent(new CustomEvent("spoken", { detail: code }));
  }
  addEventListener("message", (e) => {
    if (!e.data || typeof e.data.vw_lang !== "string") return;
    e.stopImmediatePropagation();
    pads(e.data.vw_pads, e.data.vw_show);
    speak(e.data.vw_lang);
  });
  const pads = (kind, show) => { // whose buttons pad.js draws, and whether they or the keys are shown (without: what was used last)
    const d = document.documentElement.dataset;
    d.pads = kind === "playstation" ? kind : "xbox";
    if (show === "keys" || show === "pad") d.show = show; else delete d.show;
  };
  async function ask(tries) {
    try {
      const now = await (await fetch(`https://${GetParentResourceName()}/vw_lang`, { method: "POST", body: "{}" })).json();
      pads(now.pads, now.show);
      return speak(now.code);
    }
    catch { if (tries > 0) setTimeout(() => ask(tries - 1), 1000); }
  }
  ask(20);
})();
