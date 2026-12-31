// Tunnel's Help: finding a page as you type, and where you are on this one. What's typed stays in the browser:
// the list of everything there is to find comes once, from Tunnel's own site (help/search.json).
document.documentElement.classList.add("js");
const find = document.querySelector("#find"), found = document.querySelector("#found");
const every = document.querySelector(".every"), pages = document.querySelector("#pages");
let all = null, picked = -1;

every?.addEventListener("click", () => every.setAttribute("aria-expanded", String(pages.classList.toggle("open"))));

const simple = (text) => text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f’']/g, "");
const fetchAll = async () => {
  all ??= fetch(find.dataset.index).then((answer) => answer.json()).then((list) => list.map((one) => ({ ...one, P: simple(one.p), H: simple(one.h), T: simple(one.t), W: simple(one.w || "") })));
  try { return await all; } catch { all = null; return []; }
};
const safe = (text) => text.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
const marked = (text, words) => { // the words that were typed, in the light
  const at = words.flatMap((word) => { const i = simple(text).indexOf(word); return i < 0 || simple(text).length !== text.length ? [] : [[i, i + word.length]]; }).sort((a, b) => a[0] - b[0]);
  let out = "", from = 0;
  for (const [a, b] of at) if (a >= from) { out += `${safe(text.slice(from, a))}<mark>${safe(text.slice(a, b))}</mark>`; from = b; }
  return out + safe(text.slice(from));
};
const show = (open) => { found.hidden = !open; find.setAttribute("aria-expanded", String(open)); if (!open) { picked = -1; find.removeAttribute("aria-activedescendant"); } };

const look = async () => {
  const words = simple(find.value).split(/\s+/).filter(Boolean);
  if (!words.length) return show(false);
  const list = await fetchAll();
  const start = (text, word) => new RegExp(`(^|[^a-z0-9])${word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}`).test(text);
  const hits = list.map((one, i) => {
    let score = 0;
    for (const word of words) {
      const here = (start(one.H, word) ? 6 : 0) + (start(one.P, word) ? (one.h ? 2 : 9) : 0) + (start(one.T, word) ? 1.5 : 0) + (start(one.W, word) ? 5 : 0);
      if (!here) return null;
      score += here;
    }
    return { one, score: score - i / 1e4 };
  }).filter(Boolean).sort((a, b) => b.score - a.score)
    .filter((hit, i, hits) => !hit.one.h || hits.findIndex((other) => other.one.h === hit.one.h) === i).slice(0, 8); // (a question several pages answer comes once)
  if (simple(find.value).split(/\s+/).filter(Boolean).join() !== words.join()) return; // typed on meanwhile
  picked = -1;
  found.innerHTML = hits.length ? hits.map(({ one }, i) => {
    const at = Math.max(0, ...words.map((word) => one.T.indexOf(word))), from = at > 60 ? one.t.indexOf(" ", at - 50) + 1 : 0;
    const some = (from ? "… " : "") + one.t.slice(from, from + 120).replace(/\s\S*$/, "") + (one.t.length > from + 120 ? " …" : "");
    return `<a role="option" id="hit${i}" href="${find.dataset.up}${one.u}"><b>${marked(one.h || one.p, words)}</b><small>${one.h ? `${safe(one.p)} · ` : ""}${marked(some, words)}</small></a>`;
  }).join("") : `<p>Nothing by that name. Try one plain word, like “subtitles”.</p>`;
  show(true);
};
find.addEventListener("focus", () => { fetchAll(); if (find.value) look(); });
find.addEventListener("input", look);
find.form.addEventListener("submit", (e) => { e.preventDefault(); (found.children[Math.max(0, picked)]?.closest("a"))?.click(); });
find.addEventListener("keydown", (e) => {
  const hits = [...found.querySelectorAll("a")];
  if (e.key === "Escape") { find.value = ""; show(false); find.blur(); }
  if (!["ArrowDown", "ArrowUp"].includes(e.key) || !hits.length) return;
  e.preventDefault();
  picked = (picked + (e.key === "ArrowDown" ? 1 : -1) + hits.length) % hits.length;
  hits.forEach((hit, i) => hit.setAttribute("aria-selected", String(i === picked)));
  hits[picked].scrollIntoView({ block: "nearest" });
  find.setAttribute("aria-activedescendant", hits[picked].id);
});
document.addEventListener("pointerdown", (e) => { if (!find.form.contains(e.target)) show(false); });
found.addEventListener("click", (e) => { if (e.target.closest("a")) show(false); });
document.addEventListener("keydown", (e) => {
  if (e.key !== "/" || e.metaKey || e.ctrlKey || e.altKey || e.target.closest("input, textarea")) return;
  e.preventDefault();
  find.focus();
});

/* ---------- Where you are on the page ---------- */
const links = new Map([...document.querySelectorAll(".toc a")].map((a) => [document.getElementById(a.hash.slice(1)), a]));
const follow = () => {
  let now = null;
  for (const el of links.keys()) if (el.getBoundingClientRect().top < 160) now = el;
  if (innerHeight + scrollY > document.documentElement.scrollHeight - 40) now = [...links.keys()].at(-1);
  links.forEach((a, el) => a.classList.toggle("on", el === now));
};
addEventListener("scroll", follow, { passive: true });
follow();
const here = document.querySelector("#pages [aria-current]"), side = document.querySelector(".help aside"); // the list opens at this page
if (here && side && side.scrollHeight > side.clientHeight) side.scrollTop = here.offsetTop - side.clientHeight / 2;
const asked = () => { const d = location.hash && document.getElementById(decodeURIComponent(location.hash.slice(1))); if (d?.tagName === "DETAILS") d.open = true; };
addEventListener("hashchange", asked);
asked();
