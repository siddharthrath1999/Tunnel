// Tunnel's website: gentle reveals as things scroll in, a sky of twinkling stars over the
// lighthouse, loops that play only while they're on screen, and formats that glow in turn.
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
document.querySelectorAll(".reveal, .libwin, .chips, .promise, .step").forEach((el) => reveal.observe(el));

const sky = document.querySelector(".stars");
if (sky && !reduce) {
  for (let i = 0; i < 80; i++) {
    const star = document.createElement("i");
    const size = 1 + Math.random() * 1.7;
    star.style.cssText = `left:${(Math.random() * 100).toFixed(2)}%;top:${(Math.random() * 54).toFixed(2)}%;` +
      `width:${size.toFixed(1)}px;height:${size.toFixed(1)}px;` +
      `animation-delay:${(-Math.random() * 7).toFixed(2)}s;animation-duration:${(3 + Math.random() * 5).toFixed(2)}s`;
    sky.appendChild(star);
  }
}

const videos = new IntersectionObserver((entries) => {
  for (const { target, isIntersecting } of entries) {
    if (isIntersecting && !reduce) target.play().catch(() => {});
    else target.pause();
  }
}, { threshold: 0.2 });
document.querySelectorAll("video").forEach((video) => {
  video.muted = true;
  if (reduce) video.removeAttribute("autoplay");
  videos.observe(video);
});

const chips = [...document.querySelectorAll(".chips li")];
chips.forEach((chip, i) => (chip.style.transitionDelay = `${(i * 0.045).toFixed(3)}s`));
if (chips.length && !reduce) {
  let turn = 0;
  setInterval(() => {
    chips.forEach((chip) => chip.classList.remove("glow"));
    chips[turn % chips.length].classList.add("glow");
    chips[(turn + 6) % chips.length].classList.add("glow");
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
