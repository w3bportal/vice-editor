// Copyright (c) 2026 Vice Republic. MIT License: see LICENSE.
// Draws what client.luau says ("view", "list", "time", "far", "fx", "words", "pic", "rec") and tells it what was clicked. Nothing is decided here,
// and the keys are not read here.
const $ = (q) => document.querySelector(q), $$ = (q) => [...document.querySelectorAll(q)];
const tell = (name, body = {}) => fetch(`https://${GetParentResourceName()}/${name}`, { method: "POST", body: JSON.stringify(body) }).catch(() => {});
const act = (name, more) => tell("act", { name, ...more });
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
const arr = (x) => (Array.isArray(x) ? x : []); // an empty Luau table arrives as {}
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const time = (ms) => { const a = Math.round(ms / 10), two = (n) => String(n).padStart(2, "0"); return `${two(Math.floor(a / 6000))}:${two(Math.floor(a / 100) % 60)}.${two(a % 100)}`; };
let v = {}, list = [], first = 0, rowFirst = 0, drag = null, shownPage = "", over = null;
const pics = new Map(), asked = new Set(), coming = new Map();

// The dashed signs behind the pages: play, pause, stop, on, back, next, last.
(() => {
  const tri = (x, y, w = 70) => `M${x + 5} ${y + 2}Q${x} ${y} ${x} ${y + 6}V${y + 76}Q${x} ${y + 83} ${x + 6} ${y + 80}L${x + w} ${y + 46}Q${x + w + 6} ${y + 41} ${x + w} ${y + 37}Z`;
  const irt = (x, y, w = 70) => `M${x + w - 5} ${y + 2}Q${x + w} ${y} ${x + w} ${y + 6}V${y + 76}Q${x + w} ${y + 83} ${x + w - 6} ${y + 80}L${x} ${y + 46}Q${x - 6} ${y + 41} ${x} ${y + 37}Z`;
  const box = (x, y, w, r) => `M${x + r} ${y}H${x + w - r}Q${x + w} ${y} ${x + w} ${y + r}V${y + 82 - r}Q${x + w} ${y + 82} ${x + w - r} ${y + 82}H${x + r}Q${x} ${y + 82} ${x} ${y + 82 - r}V${y + r}Q${x} ${y} ${x + r} ${y}Z`;
  const half = (x, y) => `M${x + 66} ${y + 32}L${x + 8} ${y + 2}Q${x} ${y} ${x} ${y + 6}V${y + 76}Q${x} ${y + 83} ${x + 6} ${y + 80}L${x + 66} ${y + 49}`;
  const flah = (x, y) => `M${x + 6} ${y + 32}L${x + 64} ${y + 2}Q${x + 72} ${y} ${x + 72} ${y + 6}V${y + 76}Q${x + 72} ${y + 83} ${x + 66} ${y + 80}L${x + 6} ${y + 49}`;
  const S = {
    play: (x, y) => tri(x, y), pause: (x, y) => box(x, y, 34, 14) + box(x + 45, y, 34, 14), stop: (x, y) => box(x, y, 82, 5),
    on: (x, y) => half(x, y) + tri(x + 65, y), rew: (x, y) => irt(x, y, 70) + flah(x + 65, y), next: (x, y) => tri(x, y) + box(x + 77, y, 32, 14), last: (x, y) => box(x, y, 32, 14) + irt(x + 38, y),
  };
  const AT = [["last", 132, -36], ["last", 1196, 84], ["last", 1102, 911], ["play", 678, -26], ["play", 1418, 37], ["play", 10, 110], ["play", 1676, 107], ["play", 927, 226], ["play", 539, 336], ["play", 1443, 476], ["play", 1687, 428], ["play", 1649, 764], ["play", -48, 311],
    ["pause", 844, 85], ["pause", -3, 205], ["pause", 1402, 335], ["pause", 64, 844], ["on", 1011, 125], ["on", 163, 244], ["on", 1527, 376], ["on", 82, 625], ["on", 1723, 618], ["rew", 1418, 179], ["stop", 472, 187], ["stop", 991, 437], ["stop", 258, 952], ["stop", 1839, 318], ["next", 159, 391]];
  $("#back").innerHTML = AT.map(([k, x, y]) => `<path d="${S[k](x, y)}"/>`).join("");
})();

// A key or a button as it stands on the controller they have.
const PS = { A: "✕", B: "○", X: "□", Y: "△", LB: "L1", RB: "R1", LT: "L2", RT: "R2", "LT+LB": "L2+L1", "RT+RB": "R2+R1", View: "Create" };
function key(name, pad) {
  const word = pad && v.ps ? PS[name] ?? name : name;
  return el("kbd", pad && /^[ABXYLR]$/.test(name) ? "round" : pad ? "cond" : "", word);
}
function prompts() {
  const all = arr(v.prompts);
  $("#keysbar").hidden = !all.length || (v.page === "edit" && v.hidden);
  $("#keysbar").classList.toggle("panel", v.page === "edit" || v.page === "run");
  $("#keysbar").replaceChildren(...all.map(([label, keys, buttons, does]) => {
    const s = el("span", "", label);
    if (does) s.dataset.do = does;
    const names = arr(v.pad ? buttons : keys);
    if (v.pad && names.length > 1) s.append(key(names.map((n) => (v.ps ? PS[n] ?? n : n)).join(" "), true)); // one wide key, as "LT RT"
    else s.append(...names.map((n) => key(n, v.pad)));
    return s;
  }));
}
function notice() {
  const n = $("#notice");
  n.hidden = !v.notice || (v.page === "edit" && v.hidden);
  n.textContent = v.notice ?? "";
  n.classList.toggle("low", v.page !== "edit");
  n.classList.toggle("mic", !!v.mic);
  n.classList.toggle("live", !!v.mic?.on);
  n.style.setProperty("--level", `${clamp(v.mic?.level ?? 0, 0, 100)}%`);
}

function picture(name) {
  if (!name) return null;
  if (!pics.has(name) && !asked.has(name)) { asked.add(name); tell("pic", { name }); }
  return pics.get(name) || null;
}
const SEEN = 10; // rows of a list on the screen
function lists() {
  const at = v.sel - 1;
  first = clamp(first, at - SEEN + 1, at);
  first = clamp(first, 0, Math.max(0, list.length - SEEN));
  const checks = arr(v.checks);
  $("#list").replaceChildren(...list.slice(first, first + SEEN).map((r, n) => {
    const i = first + n, row = el("div", "row" + (i === at ? " on" : ""));
    row.dataset.i = i + 1;
    if (over === "new") row.style.setProperty("--n", n); else row.style.animation = "none";
    if (v.page === "pick") row.append(el("i", "box" + (checks[i] ? " yes" : "")));
    const p = el("i", "pic"), src = picture(r.pic);
    if (src) p.style.backgroundImage = `url(${src})`; else p.classList.add("none");
    const b = el("b"); b.dataset.raw = ""; b.textContent = r.name;
    row.append(p, b, el("span", "", r.right));
    return row;
  }));
  over = null;
  $("#bar").hidden = list.length <= SEEN;
  $("#bar i").style.cssText = `top:${(first / list.length) * 100}%;height:${Math.max(6, (SEEN / list.length) * 100)}%`;
  const big = picture(v.pic);
  $("#picture img").hidden = !big;
  if (big && $("#picture img").getAttribute("src") !== big) $("#picture img").src = big;
}

// Line by line, so that each is found among the words of their language.
const lines = (e, text) => e.replaceChildren(...String(text ?? "").split("\n").flatMap((t, i) => (i ? [document.createTextNode("\n"), t] : [t])).map((t) => (typeof t === "string" ? document.createTextNode(t) : t)));
// "23 Dec 2026" as it is written in their language.
const dates = (t) => { const l = document.documentElement.lang; return l === "en" ? t : t.replace(/\b\d+ [A-Z][a-z]{2} \d{4}\b/, (d) => new Date(d).toLocaleDateString(l, { day: "numeric", month: "short", year: "numeric" })); };

function full() {
  const p = v.page, listed = p === "pick" || p === "manage" || p === "projects", menu = p === "menu" || p === "ask";
  $("h1").textContent = v.title ?? "";
  $(".sub").toggleAttribute("data-raw", p === "pick"); // a name they gave, as it is written
  $(".sub").textContent = v.sub ?? "";
  $("#menu").hidden = $("#about").hidden = !menu;
  $("#name").hidden = p !== "name";
  $("#list").hidden = $("#picture").hidden = $("#card").hidden = !listed;
  $("#load").hidden = p !== "load";
  if (!listed) $("#bar").hidden = true;
  if (menu) {
    const rows = arr(v.rows);
    $("#menu").replaceChildren(...rows.map((t, i) => { const r = el("div", "row" + (i === v.sel - 1 ? " on" : "")); r.dataset.i = i + 1; r.append(el("span", "", t)); return r; }));
    $("#about h2").textContent = p === "ask" ? v.title : rows[v.sel - 1];
    lines($("#about p"), v.text);
  } else if (p === "name") {
    $("#name span").textContent = v.name;
    $("#name > p").textContent = v.hint;
    const rows = arr(v.board), [y, x] = arr(v.letter);
    $("#board").hidden = !rows.length;
    $("#board").replaceChildren(...rows.flatMap((r, i) => [...r].map((c, j) => el("i", i === y - 1 && j === x - 1 ? "on" : "", c))),
      ...["Space", "Delete", "Done"].map((c, j) => el("i", "wide" + (y === 5 && Math.ceil((x * 3) / 10) === j + 1 ? " on" : ""), c)));
  } else if (listed) {
    lists();
    const [name, ...rest] = arr(v.card);
    $("#card").hidden = !name;
    $("#card h2").textContent = name ?? "";
    lines($("#card p"), rest.map(dates).join("\n"));
  } else if (p === "load") {
    $("#load b").textContent = v.what;
    if (shownPage !== "load") far(0);
  }
}
function far(n) {
  $("#load span").textContent = n;
  $("#load > i i").style.width = n + "%";
}

const FIRST_TABS = ["Camera", "Timeline", "Effects", "Clip", "Export"], LANES = ["CAMERA", "ACTION", "TEXT", "VOICE"];
// A few tabs at a time: the strip slides so that the one chosen is in the middle, and fades where there are more.
let tabWords = "";
function tabBar(names, on, pad) {
  const bar = $("#tabs"), words = JSON.stringify([names, !!pad]);
  if (words !== tabWords || !bar.firstChild) {
    tabWords = words;
    const strip = el("div");
    strip.append(...names.map((t, i) => { const s = el("span", "", t); s.dataset.i = i + 1; return s; }));
    const hold = el("div", "strip"); hold.append(strip);
    bar.replaceChildren(key(pad ? "LB" : "Q", pad), hold, key(pad ? "RB" : "E", pad));
  }
  const hold = bar.children[1], strip = hold.firstChild;
  [...strip.children].forEach((s, i) => s.classList.toggle("on", i === on));
  const s = strip.children[on], room = strip.scrollWidth - hold.clientWidth;
  const x = room > 1 && s ? Math.max(0, Math.min(room, s.offsetLeft + s.offsetWidth / 2 - hold.clientWidth / 2)) : 0;
  strip.style.transform = `translateX(${-x}px)`;
  hold.classList.toggle("before", x > 1); hold.classList.toggle("after", room - x > 1);
}

function editor() {
  const TABS = arr(v.tabs).length ? v.tabs : FIRST_TABS;
  $("#panel").hidden = $("#line").hidden = !!v.hidden;
  tabBar(TABS, v.tab - 1, v.pad);
  $("#panel > h2").textContent = v.name ?? TABS[v.tab - 1];
  $("#edit").classList.toggle("lanes", !!v.lanes);
  $("#edit").classList.toggle("four", arr(v.lanes?.rows).length > 3);
  $("#lanes").hidden = !v.lanes;
  if (v.lanes) lanes();
  const skip = v.skip ?? 0, many = v.many ?? 0; // of a long list only the rows that are seen come
  const ROWS = arr(v.lanes?.rows).length > 3 ? 10 : v.lanes ? 11 : 14;
  const rows = arr(v.rows), at = v.sel - 1 - skip;
  rowFirst = clamp(clamp(rowFirst, at - ROWS + 1, at), 0, Math.max(0, rows.length - ROWS));
  const made = rows.slice(rowFirst, rowFirst + ROWS).map((r, n) => {
    const i = rowFirst + n, d = el("div", i === at ? "on" : "");
    d.dataset.i = i + 1 + skip;
    d.append(el("b", "", r.label));
    const s = el("span");
    if (i === at && r.kind === "choice") { const l = el("s", "", "‹"), g = el("s", "", "›"); l.dataset.go = "left"; g.dataset.go = "right"; s.append(l, r.value ?? "", g); } else s.textContent = r.value ?? "";
    d.append(s);
    if (r.kind === "slider") { const e = el("em"), f = el("i"); f.style.width = `${(r.far ?? 0) * 100}%`; e.append(f); d.append(e); }
    return d;
  });
  if (drag?.kind === "row") made.forEach((d, i) => { const was = $$("#rows > div")[i], e = d.querySelector("em i"), o = was?.querySelector("em i"); if (o && e && was.dataset.i === d.dataset.i) { o.style.width = e.style.width; was.querySelector("span").textContent = d.querySelector("span").textContent; } });
  else $("#rows").replaceChildren(...made);
  const all = many || rows.length;
  $("#rowbar").hidden = all <= ROWS;
  $("#rowbar i").style.cssText = `top:${((rowFirst + skip) / all) * 100}%;height:${Math.max(3, (ROWS / all) * 100)}%`;
  $("#help").textContent = window.T ? T(v.help ?? "") : v.help ?? "";
  const room = $("#help"), end = () => room.getBoundingClientRect().bottom > $("#panel").getBoundingClientRect().bottom - 4;
  room.className = ""; if (!v.hidden && end()) { room.className = "long"; if (end()) room.className = "longest"; } // a long text in smaller letters
  $("#line b").textContent = v.clip;
  line();
}
// The rows of the timeline: {at = the row, sel = the part chosen in it, rows = three lists of {t, len, name, kind}, and with voices a fourth, with their peaks (0 to 100)}.
function lanes() {
  const L = v.lanes;
  $("#lanes").replaceChildren(...LANES.slice(0, arr(L.rows).length).map((name, n) => {
    const d = el("div", n === L.at - 1 ? "at" : ""), p = el("p");
    d.dataset.lane = n + 1;
    arr(arr(L.rows)[n]).forEach((x, i) => {
      const b = el("i", `${n === 0 ? "shot " : ""}${x.kind}${x.len > 0 ? "" : " point"}${n === L.at - 1 && i === L.sel - 1 ? " on" : ""}`, x.name);
      b.dataset.i = i + 1; if (n === 2) b.dataset.raw = ""; // their own words stay as they wrote them
      b.style.left = share(x.t);
      if (x.len > 0) b.style.width = `calc(${share(Math.min(x.len, v.ms - x.t))} - ${n === 0 ? 2 : 0}px)`;
      else if (x.t > v.ms * 0.93) b.style.transform = "translateX(-100%)";
      const peaks = arr(x.peaks);
      if (peaks.length) b.replaceChildren(el("s", "", x.name)); // its name on a plain ground, the bars beside it
      if (peaks.length) b.insertAdjacentHTML("afterbegin", `<svg viewBox="0 0 ${peaks.length} 100" preserveAspectRatio="none"><path d="${peaks.map((h, k) => `M${k + 0.5} ${50 - Math.max(3, +h || 0) * 0.46}V${50 + Math.max(3, +h || 0) * 0.46}`).join("")}"/></svg>`);
      p.append(b);
    });
    p.append(el("u"));
    d.append(el("b", "", name), p);
    return d;
  }));
}
const share = (ms) => `${clamp(ms / Math.max(1, v.ms), 0, 1) * 100}%`;
function line() {
  $("#line span").textContent = `${time(v.at ?? 0)} / ${time(v.ms ?? 0)}`;
  $("#head").style.left = share(v.at);
  for (const u of $$("#lanes u")) u.style.left = share(v.at);
  $("#cuts").replaceChildren(...arr(v.cuts).map((t) => { const i = el("i"); i.style.left = share(t); return i; }));
  $("#from").style.left = $("#kept").style.left = share(v.from);
  $("#to").style.left = share(v.to);
  $("#kept").style.right = `calc(100% - ${share(v.to)})`;
  $("#keys").replaceChildren(...arr(v.keys).map((t) => { const i = el("i", Math.abs(t - v.at) <= 25 ? "on" : ""); i.style.left = share(t); i.dataset.ms = t; return i; }));
}

// Two bars that leave a picture of `ratio` free.
function bars(a, b, ratio) {
  const [x, y] = String(ratio ?? "").split(":").map(Number), want = x / y, have = innerWidth / innerHeight;
  for (const e of [a, b]) { e.style.cssText = ""; e.hidden = !(want > 0) || Math.abs(want - have) < 0.01; }
  if (!(want > 0)) return;
  if (want > have) { const h = `${((1 - have / want) / 2) * 100}%`; a.style.cssText = `left:0;right:0;top:0;height:${h}`; b.style.cssText = `left:0;right:0;bottom:0;height:${h}`; }
  else { const w = `${((1 - want / have) / 2) * 100}%`; a.style.cssText = `top:0;bottom:0;left:0;width:${w}`; b.style.cssText = `top:0;bottom:0;right:0;width:${w}`; }
}
const TINTS = { Warm: "#ff8a2b", Cold: "#2b7bff", Pink: "#ff3f9c", Teal: "#00c2a8", Night: "#081a4a", Sepia: "#8a5a22" };
const COLOURS = { White: "#fff", Pink: "#ff7dbb", Yellow: "#ffd64a", Red: "#ff4040", Blue: "#5c9dff", Green: "#58e08a", Orange: "#ff9a3d" };
let look = null;
function words(list) {
  $("#words").hidden = !list.length;
  $("#words").replaceChildren(...list.map((w) => {
    const p = el("p", `${w.style} ${String(w.place).split(" ").pop()}`), all = [...w.text], n = w.n ?? all.length;
    p.append(all.slice(0, n).join(""));
    if (n < all.length) p.append(el("span", "", all.slice(n).join(""))); // keeps its place while it is typed
    p.style.color = COLOURS[w.colour] ?? "#fff";
    p.style.opacity = w.seen;
    return p;
  }));
}
function effects(f) {
  look = f.black === undefined ? null : f;
  $("#fx").hidden = !look;
  if (!look) return;
  const set = (id, on, opacity) => { $(id).hidden = !on; $(id).style.opacity = opacity; };
  $("#tint").style.background = TINTS[f.tint] ?? "none";
  set("#tint", TINTS[f.tint] && f.tone > 0, (f.tone / 100) * 0.5);
  set("#vignette", f.vignette > 0, f.vignette / 100);
  set("#grain", f.grain > 0, f.grain / 100);
  set("#lines", f.lines > 0, (f.lines / 100) * 0.5);
  set("#black", f.black > 0, f.black);
  $("#flash").style.background = COLOURS[f.light] ?? "#fff";
  set("#flash", f.flash > 0, f.flash);
  bars($("#barA"), $("#barB"), f.bars);
}

// The focus guide: a dot for each place, green where the picture is sharp there.
function focus(dots, cols) {
  const f = $("#focus");
  if (f.children.length !== dots.length) f.replaceChildren(...dots.map((_, i) => { const e = el("i"); e.style.left = `${((i % cols) + 0.5) / cols * 100}%`; e.style.top = `${(Math.floor(i / cols) + 0.5) / (dots.length / cols) * 100}%`; return e; }));
  dots.forEach((on, i) => f.children[i].classList.toggle("on", !!on));
}

// The arrows (or rings) on the thing chosen in the Scene tab: g = {mode, at: [u, v], lines: [[id, u, v, ...], ...], held}, 0 to 1 over the picture.
let giz = null;
const px = (u, w) => [u * innerWidth, w * innerHeight];
function gizmo(g) {
  giz = g.on ? g : null;
  const s = $("#gizmo");
  s.toggleAttribute("hidden", !giz);
  if (!giz) return;
  s.setAttribute("viewBox", `0 0 ${innerWidth} ${innerHeight}`);
  const [cx, cy] = px(...arr(g.at)), k = innerHeight / 1080;
  const parts = arr(g.lines).map(([id, ...p]) => {
    const pts = [];
    for (let i = 0; i < p.length; i += 2) if (p[i] !== -1 || p[i + 1] !== -1) pts.push(px(p[i], p[i + 1]));
    if (!pts.length) return "";
    const cls = `${id}${g.held === id ? " held" : g.held ? " dim" : ""}`;
    if (g.mode !== "move") { const d = "M" + pts.map((q) => q.map((n) => n.toFixed(1)).join(" ")).join("L"); return `<g class="${cls}" data-id="${id}"><path class="grip" d="${d}"/><path d="${d}"/></g>`; }
    const [x, y] = pts[0], a = Math.atan2(y - cy, x - cx), l = 18 * k, w = 8 * k;
    const tip = `${x + Math.cos(a) * l} ${y + Math.sin(a) * l}`, one = `${x - Math.sin(a) * w} ${y + Math.cos(a) * w}`, two = `${x + Math.sin(a) * w} ${y - Math.cos(a) * w}`;
    return `<g class="${cls}" data-id="${id}"><path class="grip" d="M${cx} ${cy}L${tip}"/><path d="M${cx} ${cy}L${x} ${y}"/><path class="tip" d="M${tip}L${one}L${two}Z"/></g>`;
  });
  s.innerHTML = parts.join("") + `<g class="c${g.held === "c" ? " held" : g.held ? " dim" : ""}" data-id="c"><circle class="grip" cx="${cx}" cy="${cy}" r="${17 * k}"/><circle cx="${cx}" cy="${cy}" r="${11 * k}"/></g>`;
}

function draw() {
  const edit = v.page === "edit";
  $("#full").hidden = edit || v.page === "run" || !v.page;
  $("#edit").hidden = !edit;
  $("#guide").hidden = !(edit && v.aspect);
  if (edit) bars(...$("#guide").children, v.aspect);
  $("#grid").hidden = !(edit && v.grid);
  $("#focus").hidden = !(edit && v.focus);
  $("#dot").hidden = !(edit && v.dot && !v.hidden);
  $("#words").style.visibility = $("#fx").style.visibility = $("#air").style.visibility = edit || v.page === "run" ? "" : "hidden";
  if (edit) editor(); else full();
  prompts();
  notice();
  shownPage = v.page;
}

let rec = 0;
setInterval(() => { if (rec) { const s = Math.floor((performance.now() - rec) / 1000); $("#rec span").textContent = `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`; } }, 200);
addEventListener("resize", () => { if (look) effects(look); if (v.page) draw(); });
addEventListener("message", ({ data: d }) => {
  if (d.action === "view") { v = d; draw(); }
  else if (d.action === "list") { list = arr(d.rows); first = 0; over = "new"; if (["pick", "manage", "projects"].includes(v.page)) lists(); }
  else if (d.action === "time") { v.at = d.at; if (v.page === "edit") line(); }
  else if (d.action === "far") far(d.far);
  else if (d.action === "fx") effects(d);
  else if (d.action === "focus") focus(arr(d.dots), d.cols);
  else if (d.action === "gizmo") gizmo(d);
  else if (d.action === "words") words(arr(d.list));
  else if (d.action === "pic") { // in parts
    const all = (coming.get(d.name) || "") + (d.data || "");
    if (!d.last) { coming.set(d.name, all); return; }
    coming.delete(d.name); asked.delete(d.name); pics.set(d.name, all); if (pics.size > 120) pics.delete(pics.keys().next().value); if (["pick", "manage", "projects"].includes(v.page)) lists(); }
  else if (d.action === "rec") { rec = d.on ? performance.now() : 0; $("#rec span").textContent = "00:00"; $("#rec").hidden = !d.on; }
  else if (d.action === "close") { v = {}; drag = null; for (const q of ["#full", "#edit", "#notice", "#keysbar", "#guide", "#grid", "#dot", "#focus"]) $(q).hidden = true; gizmo({}); }
});

// The mouse
let mx = -1, my = -1, sent = 0;
const msAt = (x) => { const r = $("#track").getBoundingClientRect(); return clamp((x - r.left) / r.width, 0, 1) * v.ms; };
function pull(x, end) {
  const t = performance.now();
  if (!end && t - sent < 30) return;
  sent = t;
  if (drag.kind === "gizmo") act("gizmo", { side: "move", u: x / innerWidth, v: my / innerHeight, step: drag.step });
  else if (drag.kind === "row") act("row", { i: drag.i, what: "set", far: clamp((x - drag.left) / drag.width, 0, 1) });
  else if (drag.kind === "part") { if (drag.side && (drag.far ||= Math.abs(x - drag.x) > 3)) act("part", { lane: drag.lane, i: drag.i, side: drag.side, ms: msAt(x - drag.off) }); }
  else if (drag.side) act("trim", { side: drag.side, ms: msAt(x) });
  else act("seek", { ms: msAt(x) });
}
addEventListener("mousemove", (e) => {
  if (e.clientX === mx && e.clientY === my) return; // a new row under a mouse that lies there
  const lay = mx < 0;
  mx = e.clientX; my = e.clientY;
  if (drag) { drag.step = e.shiftKey; return pull(mx); }
  if (lay) return;
  const r = e.target.closest?.("#menu .row, #list .row");
  if (r && +r.dataset.i !== v.sel) act("over", { i: +r.dataset.i });
});
addEventListener("mousedown", (e) => {
  if (e.button !== 0) return;
  const slider = e.target.closest?.("#rows em"), end = e.target.closest?.(".end"), track = e.target.closest?.("#track"), mark = e.target.closest?.("#keys i"), row = e.target.closest?.("#lanes > div"), part = e.target.closest?.("#lanes i");
  const arrow = e.target.closest?.("#gizmo g");
  if (arrow) {
    act("gizmo", { side: "down", id: arrow.dataset.id, u: e.clientX / innerWidth, v: e.clientY / innerHeight });
    mx = e.clientX; my = e.clientY;
    drag = { kind: "gizmo", x: e.clientX, y: e.clientY };
    return;
  }
  if (v.page === "edit" && !v.edit && !e.target.closest?.("#panel, #line, #keysbar")) return act("gizmo", { side: "click", u: e.clientX / innerWidth, v: e.clientY / innerHeight });
  if (part) { // its ends are longer or shorter, the middle is all of it; a shot only has its cut
    const b = part.getBoundingClientRect(), grip = (9 / 1080) * innerHeight, lane = +row.dataset.lane, shot = lane === 1;
    const side = shot ? (e.clientX - b.left <= grip && part.dataset.i !== "1" ? "from" : null) : !part.classList.contains("point") && b.right - e.clientX <= grip ? "to" : "all";
    act("part", { lane, i: +part.dataset.i, side: "press" });
    drag = { kind: "part", lane, i: +part.dataset.i, side, x: e.clientX, off: e.clientX - (side === "to" ? b.right : b.left) };
    return;
  }
  if (row) return act("lane", { i: +row.dataset.lane, ms: e.target.closest("p") ? msAt(e.clientX) : undefined });
  if (slider) { const b = slider.getBoundingClientRect(); drag = { kind: "row", i: +slider.closest("[data-i]").dataset.i, left: b.left, width: b.width }; pull(e.clientX, true); }
  else if (mark) act("seek", { ms: +mark.dataset.ms });
  else if (end) drag = { kind: "line", side: end.id, x: e.clientX };
  else if (track) { drag = { kind: "line" }; pull(e.clientX, true); }
});
addEventListener("mouseup", (e) => { if (!drag) return; if (drag.kind === "gizmo") { act("gizmo", { side: "up" }); drag = null; return; } if (!drag.side || drag.x !== e.clientX) pull(e.clientX, true); if (drag.far) act("part", { lane: drag.lane, i: drag.i, side: "drop" }); drag = null; if (v.page) draw(); });
addEventListener("click", (e) => {
  const go = e.target.closest?.("[data-go]"), row = e.target.closest?.("#rows > div"), tab = e.target.closest?.("#tabs span"), does = e.target.closest?.("[data-do]"), line_ = e.target.closest?.("#menu .row, #list .row");
  if (does) act(does.dataset.do);
  else if (tab) act("tab", { i: +tab.dataset.i });
  else if (go) act("row", { i: +row.dataset.i, what: go.dataset.go });
  else if (row && !e.target.closest("em")) act("row", { i: +row.dataset.i, what: row.classList.contains("on") || arr(v.rows)[row.dataset.i - 1 - (v.skip ?? 0)]?.kind === "action" ? "press" : "look" });
  else if (line_) act("click", { i: +line_.dataset.i, twice: e.detail > 1 });
});
addEventListener("wheel", (e) => { if (v.page && Math.abs(e.deltaY) > 1) act(e.deltaY > 0 ? "down" : "up"); }, { passive: true });
addEventListener("contextmenu", (e) => e.preventDefault());
tell("ready", { wide: innerWidth / innerHeight });
