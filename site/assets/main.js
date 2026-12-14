// Tunnel's website: gentle reveals as things scroll in; a player window that settles flat as
// you reach it, with its film's own light glowing around it; a preview gliding along a
// timeline; a reel of open films and the app's screens, each coming into focus in turn;
// Up Next timed to the credits; and loops that play only while they're on screen.
// No tracking, no cookies, nothing loaded from anywhere else.
const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
const narrow = matchMedia("(max-width: 700px)");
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
  if (reduce) { // a still picture, not a loop, even if it had already started
    video.removeAttribute("autoplay");
    video.pause();
  }
  if (video.closest("[data-reel]")) return; // the reel plays only its film in focus
  video.addEventListener("shown", () => { if (!reduce) video.play().catch(() => {}); });
  video.addEventListener("hidden", () => video.pause());
  seen.observe(video);
});

// The player window on the first screen: tipped back a little while it sits low, flat by
// the time it reaches the middle of the window. It settles slowly at first, then follows.
const win = document.querySelector(".window");
if (win) {
  const tilt = () => {
    if (reduce || narrow.matches) return win.style.setProperty("--tilt", "0deg");
    const box = win.getBoundingClientRect();
    const away = (box.top + box.height / 2 - innerHeight / 2) / (innerHeight * 0.45);
    win.style.setProperty("--tilt", `${(7 * Math.min(Math.max(away, 0), 1)).toFixed(2)}deg`);
  };
  requestAnimationFrame(() => requestAnimationFrame(() => {
    tilt();
    setTimeout(() => win.classList.add("live"), 1700);
  }));
  let queued = false;
  addEventListener("scroll", () => {
    if (queued) return;
    queued = true;
    requestAnimationFrame(() => { queued = false; tilt(); });
  }, { passive: true });
  addEventListener("resize", tilt);

  // The film's own colours, glowing softly around it: a tiny copy of each moment, blurred.
  const film = win.querySelector("video");
  const glow = document.querySelector(".ambient");
  if (film && glow && !reduce) {
    const canvas = document.createElement("canvas");
    canvas.width = 48;
    canvas.height = 20;
    const pen = canvas.getContext("2d");
    glow.appendChild(canvas);
    setInterval(() => {
      if (onScreen.has(film) && !film.paused && film.readyState >= 2) pen.drawImage(film, 0, 0, 48, 20);
    }, 120);
  }
}

// A preview of each moment, gliding along the timeline with the pointer.
const peek = document.querySelector("[data-peek]");
if (peek && !reduce) {
  const pics = [...peek.querySelectorAll("img")];
  const time = peek.querySelector(".at");
  const stage = peek.closest(".stage");
  let turn = Math.max(pics.findIndex((pic) => pic.classList.contains("on")), 0);
  seen.observe(stage);
  setInterval(() => {
    if (!onScreen.has(stage)) return;
    turn = (turn + 1) % pics.length;
    pics.forEach((pic, i) => pic.classList.toggle("on", i === turn));
    peek.style.setProperty("--at", pics[turn].dataset.at);
    time.textContent = pics[turn].dataset.time;
  }, 1900);
}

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
  const play = (film) => films.forEach((f) => {
    const video = f.querySelector("video");
    if (f === film && onScreen.has(reel) && !reduce) video.play().catch(() => {});
    else video.pause();
  });
  turning(reel, films, {
    every: 5200,
    place: (i, focus) => {
      let d = (i - focus + films.length) % films.length;
      if (d > 2) d -= films.length;
      return d;
    },
    focus: (film, n) => {
      play(film);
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

// Up Next, timed to the episode: it comes up as the credits roll, six seconds into the clip,
// and Next episode fills up until the clip loops.
const upnext = document.querySelector("[data-upnext]");
if (upnext && !reduce) {
  const video = upnext.querySelector("video");
  const offer = upnext.querySelector(".upnext");
  const follow = () => {
    if (onScreen.has(video)) {
      const t = video.currentTime;
      offer.classList.toggle("on", t > 6 && t < 12.6);
      offer.style.setProperty("--fill", `${(Math.min(Math.max((t - 6.3) / 6.1, 0), 1) * 100).toFixed(1)}%`);
    }
    requestAnimationFrame(follow);
  };
  requestAnimationFrame(follow);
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

// The subtitle scenes tell their story on a loop while they're on screen: each step is set
// on the scene for a while, and the stylesheet does the moving. Without this script, or
// with less motion asked for, they simply show how the story ends.
const stories = new Map();
const storyline = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) {
    clearTimeout(stories.get(target));
    if (!isIntersecting) continue;
    const steps = target.dataset.story.split(" ").map((step) => step.split(":"));
    let turn = 0;
    const next = () => {
      const [name, ms] = steps[turn++ % steps.length];
      target.dataset.step = name;
      stories.set(target, setTimeout(next, Number(ms)));
    };
    next();
  }
}, { threshold: 0.25 });
if (!reduce) document.querySelectorAll("[data-story]").forEach((scene) => storyline.observe(scene));
