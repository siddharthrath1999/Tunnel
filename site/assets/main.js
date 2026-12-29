// Tunnel's website: things come in gently as they're reached, films play only while they're on
// screen, and the reel of open films turns by itself until someone picks a film.
// Every picture of the player is a video the app drew itself (scripts/make-player-clips.sh),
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

/* ---------- Coming in ---------- */
const reveal = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) {
    if (!isIntersecting) continue;
    target.classList.add("in");
    reveal.unobserve(target);
  }
}, { threshold: 0.12, rootMargin: "0px 0px -5% 0px" });
document.querySelectorAll(".reveal, .moments .bar").forEach((el) => reveal.observe(el));

/* ---------- Films play only while they're on screen ---------- */
const onScreen = new Set();
const seen = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) {
    if (isIntersecting) onScreen.add(target);
    else onScreen.delete(target);
    target.dispatchEvent(new Event(isIntersecting ? "shown" : "hidden"));
  }
}, { threshold: 0.2 });
const play = (video) => { if (!still) video.play().catch(() => {}); };
const reel = document.querySelector("[data-reel]");

document.querySelectorAll("video").forEach((video) => {
  video.muted = true;
  if (phone && video.dataset.phone) { // a closer cut, whose words can be read on a phone
    video.poster = video.dataset.phone + ".jpg";
    video.dataset.still = video.dataset.phone + "-still.jpg";
    video.src = video.dataset.phone + ".mp4";
  }
  // Someone who asks for less motion gets a still picture: the player's, with its controls up.
  if (still && video.dataset.still) video.poster = video.dataset.still;
  // Some versions of Safari refuse a film from a server that can't send it in parts, as
  // Cloudflare's can't. Then the whole file comes at once (5 MB at most), and plays.
  video.addEventListener("error", async () => {
    const file = await fetch(video.currentSrc || video.src).catch(() => null);
    if (!file?.ok) return;
    video.src = URL.createObjectURL(await file.blob());
    const film = video.closest(".film");
    if (film ? film.dataset.pos === "0" && onScreen.has(reel) : onScreen.has(video)) play(video);
  }, { once: true });
  if (video.closest("[data-reel]")) return; // the reel plays only its film in the middle
  video.addEventListener("shown", () => play(video));
  video.addEventListener("hidden", () => video.pause());
  seen.observe(video);
});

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
    films.forEach((film, i) => { if (i !== middle) film.firstElementChild.pause(); });
    if (onScreen.has(reel)) starting = setTimeout(() => onScreen.has(reel) && play(films[middle].firstElementChild), wait);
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
  reel.addEventListener("hidden", () => { start(0); films[middle].firstElementChild.pause(); clearTimeout(turning); });
  seen.observe(reel);
}
