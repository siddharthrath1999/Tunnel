// Tunnel's website: things come in gently as they're reached, films play only while they're on
// screen, and the reel of open films turns by itself until someone picks a film.
// Every picture of the player is a video the app drew itself (scripts/make-player-clips.sh, make-demos.sh),
// so nothing here draws or moves the player, and nothing moves with the scroll.
// No tracking, no cookies, nothing loaded from anywhere else.
const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
const phone = matchMedia("(max-width: 900px)").matches;
window.tunnelReady = true; // the page shows everything if this script never runs

/* ---------- The bar at the top, and its menu on phones ---------- */
const bar = document.querySelector(".top");
const onScroll = () => bar.classList.toggle("scrolled", scrollY > 24);
addEventListener("scroll", onScroll, { passive: true });
onScroll();

const menu = bar.querySelector(".menu");
const openMenu = (open) => {
  bar.classList.toggle("open", open);
  menu.setAttribute("aria-expanded", String(open));
};
menu.addEventListener("click", () => openMenu(!bar.classList.contains("open")));
bar.querySelector("nav").addEventListener("click", (e) => { if (e.target.closest("a")) openMenu(false); });
document.addEventListener("click", (e) => { if (!bar.contains(e.target)) openMenu(false); });
document.addEventListener("keydown", (e) => {
  if (e.key !== "Escape" || !bar.classList.contains("open")) return;
  openMenu(false);
  menu.focus();
});

/* ---------- Two ways to install: the file, or a line for Homebrew ---------- */
const get = document.querySelector(".get");
if (get) {
  const ways = [...get.querySelectorAll(".ways button")];
  const choose = (way) => {
    get.dataset.on = way;
    ways.forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.way === way)));
  };
  ways.forEach((b) => b.addEventListener("click", () => choose(b.dataset.way)));
  const fromLink = () => { if (location.hash === "#homebrew") choose("homebrew"); };
  addEventListener("hashchange", fromLink);
  document.addEventListener("click", (e) => { if (e.target.closest('a[href="#homebrew"]')) choose("homebrew"); }); // a second click on it, too
  fromLink();

  get.querySelectorAll(".copy").forEach((button) => {
    const says = button.querySelector("span");
    const line = button.previousElementSibling;
    let back;
    button.addEventListener("click", async () => {
      let copied = true;
      try {
        await navigator.clipboard.writeText(line.textContent);
      } catch { // the older way; and if that's shut too, the line is marked, ready for Command-C
        getSelection().selectAllChildren(line);
        copied = document.execCommand("copy");
      }
      says.textContent = copied ? "Copied" : "Press ⌘C";
      button.classList.toggle("done", copied);
      clearTimeout(back);
      back = setTimeout(() => { says.textContent = "Copy"; button.classList.remove("done"); }, 2400);
    });
  });
}

/* ---------- Coming in ---------- */
const reveal = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) {
    if (!isIntersecting) continue;
    target.classList.add("in");
    reveal.unobserve(target);
  }
}, { threshold: 0, rootMargin: "0px 0px -3% 0px" });
document.querySelectorAll(".reveal, .moments .bar").forEach((el) => reveal.observe(el));

/* ---------- Films: fetched before they're reached, played only while they're on screen ---------- */
// Each film's box (data-film) holds a picture from the start, so it's never empty. The film comes whole, well
// before it's reached (Cloudflare can't send a part of one, and Safari won't start one that comes that way), is
// laid over its picture, and fades in as it starts to play. Without this script, or for someone who asks for
// less motion, the picture is all there is.
const onScreen = new Set();
const seen = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting, intersectionRatio } of entries) {
    const is = onScreen.has(target);
    if (intersectionRatio >= 0.3 && !is) onScreen.add(target);
    else if (!isIntersecting && is) onScreen.delete(target);
    else continue;
    target.dispatchEvent(new Event(is ? "hidden" : "shown"));
  }
}, { threshold: [0, 0.3] });
const reel = document.querySelector("[data-reel]");
const moments = document.querySelector("[data-turns]");
const shots = still ? [] : [...document.querySelectorAll("[data-film]")].filter((shot) => !phone || shot.dataset.phone !== "none");
const version = new URL(document.currentScript.src).search; // a new film is never an old one a browser kept

const wanted = new Set(); // the boxes whose films should be playing
const begin = (shot) => {
  const film = shot.querySelector("video");
  if (!film || !wanted.has(shot)) return; // it starts once it's here
  film.play().then(() => requestAnimationFrame(() => requestAnimationFrame(() => shot.classList.add("on"))), () => {}); // (a phone saving power says no: the picture stays)
};
const play = (shot) => { wanted.add(shot); fetchFilm(shot); begin(shot); };
const rest = (shot) => { wanted.delete(shot); shot.querySelector("video")?.pause(); };

const waiting = new Set(shots);
const fetchFilm = async (shot) => {
  if (!waiting.delete(shot)) return;
  await shot.querySelector("img")?.decode().catch(() => {}); // its picture first: on a slow line the film would hold it up
  const answer = await fetch(((phone && shot.dataset.phone) || shot.dataset.film) + version).catch(() => null);
  if (!answer?.ok) return;
  const film = document.createElement("video");
  film.muted = film.playsInline = true;
  film.loop = !shot.closest("[data-turns]");
  film.preload = "auto";
  film.setAttribute("aria-hidden", "true"); // the picture under it has the words
  film.addEventListener("ended", () => shot.dispatchEvent(new Event("ended")));
  film.src = URL.createObjectURL(new Blob([await answer.arrayBuffer()], { type: "video/mp4" }));
  shot.append(film);
  begin(shot);
};
// The rest come by themselves, three at a time, the nearest first; what's been passed comes last.
const away = (shot) => {
  const box = shot.getBoundingClientRect(), side = Math.abs(shot.closest(".film")?.dataset.pos ?? 0);
  return side + (box.bottom < 0 ? innerHeight * 4 - box.bottom : Math.max(0, box.top - innerHeight));
};
const sparing = navigator.connection?.saveData; // someone counting their data gets a film only as they reach it
const fetchRest = async () => {
  while (waiting.size) await fetchFilm([...waiting].sort((a, b) => away(a) - away(b))[0]);
};
if (!sparing) {
  const go = () => { fetchRest(); fetchRest(); fetchRest(); };
  if (document.readyState === "complete") go();
  else addEventListener("load", go);
}

shots.forEach((shot) => {
  if (shot.closest("[data-reel]")) return; // the reel plays only its film in the middle
  if (!shot.closest("[data-turns]")) {
    shot.addEventListener("shown", () => play(shot));
    shot.addEventListener("hidden", () => rest(shot));
  }
  seen.observe(shot);
});

/* ---------- The moments of an evening: one plays, then the next ---------- */
if (moments && !still) {
  const all = [...moments.querySelectorAll("[data-film]")], line = moments.querySelector(".bar i");
  let now = null, soon;
  const turn = (shot) => {
    clearTimeout(soon);
    if (now === shot) return;
    if (now) { rest(now); now.classList.remove("on"); now.closest("li").classList.remove("playing"); }
    now = shot;
    if (!shot) return;
    const film = shot.querySelector("video");
    if (film) film.currentTime = 0;
    shot.closest("li").classList.add("playing");
    if (!phone) { // the line along the evening goes to this moment's time
      const at = shot.closest("li").querySelector(".at").getBoundingClientRect(), whole = line.parentElement.getBoundingClientRect();
      line.style.width = `${((at.left + at.width / 2 - whole.left) / whole.width) * 100}%`;
    }
    play(shot);
  };
  const after = (shot) => { // the next one that's on screen; alone, it rests a moment and goes again
    const from = all.indexOf(shot);
    return all.map((_, i) => all[(from + 1 + i) % all.length]).find((other) => onScreen.has(other));
  };
  all.forEach((shot) => {
    shot.addEventListener("shown", () => { if (!now) turn(shot); });
    shot.addEventListener("hidden", () => { if (now === shot) turn(after(shot)); });
    shot.addEventListener("ended", () => {
      if (now !== shot) return;
      shot.classList.remove("on"); // back to its picture
      const next = after(shot);
      soon = setTimeout(() => { if (next === shot) now = null; turn(next); }, next === shot ? 1800 : 500);
    });
    shot.closest("li").addEventListener("pointerenter", (e) => { if (e.pointerType === "mouse" && onScreen.has(shot)) turn(shot); });
  });
}

/* ---------- The reel: one film in the middle, its neighbours waiting at the sides ---------- */
if (reel) {
  const films = [...reel.querySelectorAll(".film")];
  const picks = [...document.querySelectorAll(".picks button")];
  const now = document.querySelector("[data-now]");
  const slide = 1300; // as long as the stylesheet takes to move them
  let middle = films.findIndex((film) => film.dataset.pos === "0");
  let picked = false; // someone chose a film: the reel stays with it
  let resting = false; // the pointer or the keyboard is on the reel
  let starting, naming, turning;

  const start = (wait) => {
    clearTimeout(starting);
    films.forEach((film, i) => { if (i !== middle) rest(film); });
    if (onScreen.has(reel) && !still) starting = setTimeout(() => onScreen.has(reel) && play(films[middle]), wait);
  };
  const place = (i) => { // where film i belongs: -2 and 2 are out of sight
    const d = (i - middle + films.length) % films.length;
    return d > 2 ? d - films.length : d;
  };
  const move = (film, at) => { film.dataset.pos = at; };
  const jump = (film, at) => { // unseen, from one side to the other
    film.style.transition = "none";
    move(film, at);
    film.offsetWidth;
    film.style.transition = "";
  };
  const show = (n) => {
    if (n === middle) return;
    const before = films.map((film, i) => place(i));
    middle = n;
    films.forEach((film, i) => {
      const at = place(i);
      const round = Math.abs(at - before[i]) > 2; // the short way is out by one side and in by the other
      if (round && Math.abs(before[i]) < 2) move(film, Math.sign(before[i]) * 2);
      else {
        if (Math.abs(before[i]) === 2) jump(film, round ? Math.sign(at) * 2 : before[i]);
        move(film, at);
      }
      picks[i].setAttribute("aria-pressed", String(i === middle));
    });
    start(slide * 0.7);
    clearTimeout(naming);
    now.style.opacity = 0;
    naming = setTimeout(() => {
      now.querySelector("b").textContent = films[middle].dataset.title;
      now.querySelector("span").textContent = films[middle].dataset.credit;
      now.style.opacity = 1;
    }, 260);
  };
  const wait = () => {
    clearTimeout(turning);
    if (still || picked) return;
    turning = setTimeout(() => {
      if (onScreen.has(reel) && !resting) show((middle + 1) % films.length);
      wait();
    }, 6500);
  };
  const pick = (n) => {
    picked = true;
    clearTimeout(turning);
    show((n + films.length) % films.length);
  };

  picks.forEach((button, i) => button.addEventListener("click", () => pick(i)));
  films.forEach((film, i) => film.addEventListener("click", () => { if (i !== middle) pick(i); }));
  picks[0].parentElement.addEventListener("keydown", (e) => {
    const step = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
    if (!step) return;
    e.preventDefault();
    pick(middle + step);
    picks[middle].focus();
  });
  let from = null; // a swipe
  reel.addEventListener("pointerdown", (e) => { from = e.pointerType === "mouse" ? null : e.clientX; });
  reel.addEventListener("pointerup", (e) => {
    if (from !== null && Math.abs(e.clientX - from) > 36) pick(middle + (e.clientX < from ? 1 : -1));
    from = null;
  });
  const section = reel.closest("section");
  for (const [type, value] of [["pointerenter", true], ["pointerleave", false]]) {
    [reel, picks[0].parentElement].forEach((el) => el.addEventListener(type, (e) => { if (e.pointerType === "mouse") resting = value; }));
  }
  section.addEventListener("focusin", (e) => { if (e.target.matches(":focus-visible")) resting = true; });
  section.addEventListener("focusout", () => { resting = false; });
  reel.addEventListener("shown", () => { start(0); wait(); });
  reel.addEventListener("hidden", () => { start(0); rest(films[middle]); clearTimeout(turning); });
  seen.observe(reel);
}
