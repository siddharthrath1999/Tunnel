// Tunnel's website: gentle reveals as things scroll in; a reel of open films and the app's
// screens, each coming into focus in turn; and films that play only while they're on screen.
// Every picture of the player is a video the app drew itself (scripts/make-player-clips.sh),
// so nothing here draws or moves the player, and nothing moves with the scroll.
// No tracking, no cookies, nothing loaded from anywhere else.
const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
window.tunnelReady = true; // the page shows everything if this script never runs

const header = document.querySelector(".top");
const onScroll = () => header && header.classList.toggle("scrolled", scrollY > 24);
addEventListener("scroll", onScroll, { passive: true });
onScroll();

const reveal = new IntersectionObserver((entries) => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    entry.target.classList.add("in");
    reveal.unobserve(entry.target);
  }
}, { threshold: 0.16, rootMargin: "0px 0px -6% 0px" });
document.querySelectorAll(".reveal, .logos, .promise, .step").forEach((el) => reveal.observe(el));

// What's on screen now: loops play, and the turning scenes turn, only then.
const onScreen = new Set();
const seen = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) {
    if (isIntersecting) onScreen.add(target);
    else onScreen.delete(target);
    target.dispatchEvent(new Event(isIntersecting ? "shown" : "hidden"));
  }
}, { threshold: 0.2 });

document.querySelectorAll("video").forEach((video) => {
  video.muted = true;
  if (reduce) { // a still picture, not a loop: the player's, with its controls up, where there is one
    video.removeAttribute("autoplay");
    video.pause();
    if (video.dataset.still) {
      video.poster = video.dataset.still;
      video.preload = "none";
      if (video.currentSrc) video.load(); // back to its picture, even if it had already started
    }
  }
  // Some versions of Safari refuse a film from a server that can't send it in parts, as
  // Cloudflare's can't. Then the whole file comes at once (3 MB at most), and plays.
  video.addEventListener("error", async () => {
    const file = await fetch(video.currentSrc || video.src).catch(() => null);
    if (!file?.ok) return;
    video.src = URL.createObjectURL(await file.blob());
    const film = video.closest(".film");
    const inView = film ? film.dataset.pos === "0" && onScreen.has(reel) : onScreen.has(video);
    if (inView && !reduce) video.play().catch(() => {});
  }, { once: true });
  if (video.closest("[data-reel]")) return; // the reel plays only its film in focus
  video.addEventListener("shown", () => { if (!reduce) video.play().catch(() => {}); });
  video.addEventListener("hidden", () => video.pause());
  seen.observe(video);
});

// Turning scenes: the film or screen in focus comes forward, the rest sit back, softly
// blurred. They turn on their own while on screen, and a click brings one forward.
function turning(scene, items, { every, place, focus: onFocus }) {
  let focus = 0;
  let timer;
  const show = (n) => {
    focus = (n + items.length) % items.length;
    items.forEach((item, i) => {
      item.dataset.pos = place(i, focus);
      item.setAttribute("aria-pressed", String(i === focus));
    });
    onFocus(items[focus], focus);
  };
  const restart = () => {
    clearInterval(timer);
    if (!reduce) timer = setInterval(() => onScreen.has(scene) && show(focus + 1), every);
  };
  items.forEach((item, i) => item.addEventListener("click", () => { show(i); restart(); }));
  seen.observe(scene);
  restart();
}

function retitle(el, words) { // fade a caption out, change it, fade it back in
  el.style.opacity = 0;
  setTimeout(() => {
    words(el);
    el.style.opacity = 1;
  }, 260);
}

const reel = document.querySelector("[data-reel]");
if (reel) {
  const films = [...reel.querySelectorAll(".film")];
  const credit = document.querySelector("[data-reel-credit]");
  const ticks = [...document.querySelectorAll(".ticks i")];
  let starting;
  const play = (film, wait = 0) => {
    clearTimeout(starting);
    films.forEach((f) => { if (f !== film) f.querySelector("video").pause(); });
    if (!film) return;
    const video = film.querySelector("video");
    if (!onScreen.has(reel) || reduce) return video.pause();
    starting = setTimeout(() => video.play().catch(() => {}), wait);
  };
  turning(reel, films, {
    every: 5200,
    place: (i, focus) => {
      let d = (i - focus + films.length) % films.length;
      if (d > 2) d -= films.length;
      return d;
    },
    focus: (film, n) => {
      play(film, 1300); // as it arrives (the stylesheet moves it for 1.3 s)
      ticks.forEach((tick, i) => tick.classList.toggle("on", i === n));
      retitle(credit, (el) => {
        el.querySelector("i").textContent = film.dataset.title;
        el.querySelector("small").textContent = film.dataset.credit;
      });
    },
  });
  reel.addEventListener("shown", () => play(films.find((f) => f.dataset.pos === "0")));
  reel.addEventListener("hidden", () => play(null));
}

const gallery = document.querySelector("[data-gallery]");
if (gallery) {
  const shots = [...gallery.querySelectorAll(".shot")];
  const caption = document.querySelector("[data-gallery-caption]");
  turning(gallery, shots, {
    every: 4200,
    place: (i, focus) => (i - focus + shots.length) % shots.length,
    focus: (shot) => retitle(caption, (el) => {
      el.querySelector("i").textContent = shot.dataset.name;
      el.querySelector("span").textContent = shot.dataset.line;
    }),
  });
  // The screens lean a little toward the pointer, as if they were really there.
  const space = gallery.querySelector(".space");
  if (!reduce) {
    gallery.addEventListener("pointermove", (e) => {
      const box = gallery.getBoundingClientRect();
      space.style.setProperty("--rx", `${(((e.clientX - box.left) / box.width - 0.5) * 8).toFixed(2)}deg`);
      space.style.setProperty("--ry", `${(-((e.clientY - box.top) / box.height - 0.5) * 6).toFixed(2)}deg`);
    });
    gallery.addEventListener("pointerleave", () => {
      space.style.setProperty("--rx", "0deg");
      space.style.setProperty("--ry", "0deg");
    });
  }
}

// The format logos come in one after another, then glow two at a time.
const logos = [...document.querySelectorAll(".logos li")];
logos.forEach((logo, i) => (logo.style.transitionDelay = `${(i * 0.045).toFixed(3)}s`));
const wall = document.querySelector(".logos");
if (wall) {
  const settled = new MutationObserver(() => {
    if (!wall.classList.contains("in")) return;
    settled.disconnect();
    setTimeout(() => logos.forEach((logo) => (logo.style.transitionDelay = "")), 1600); // so the glow isn't held back
  });
  settled.observe(wall, { attributes: true, attributeFilter: ["class"] });
}
if (logos.length && !reduce) {
  let turn = 0;
  setInterval(() => {
    if (!wall.classList.contains("in")) return;
    logos.forEach((logo) => logo.classList.remove("glow"));
    logos[turn % logos.length].classList.add("glow");
    logos[(turn + 8) % logos.length].classList.add("glow");
    turn += 1;
  }, 1500);
}
