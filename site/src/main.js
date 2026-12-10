import Lenis from 'lenis';
import 'lenis/dist/lenis.css';
import { gsap } from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';

gsap.registerPlugin(ScrollTrigger);

const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
const finePointer = window.matchMedia('(pointer: fine)');
let lenis;
function syncMotion() {
  lenis?.destroy();
  lenis = undefined;
  if (!reducedMotion.matches && finePointer.matches) {
    lenis = new Lenis({ autoRaf: true, anchors: true, duration: 0.85, easing: (t) => 1 - Math.pow(1 - t, 4), syncTouch: false });
    lenis.on('scroll', ScrollTrigger.update);
  }
}
syncMotion();
reducedMotion.addEventListener('change', syncMotion);
finePointer.addEventListener('change', syncMotion);
window.addEventListener('pagehide', () => lenis?.destroy(), { once: true });

const sheet = document.querySelector('.capture-sheet');
const annotationStatus = document.querySelector('#annotation-status');
const descriptions = {
  arrow: 'Arrow selected. Point to what matters.',
  text: 'Text selected. Add a little context.',
  redact: 'Redaction selected. Cover the private details.',
};
document.querySelectorAll('[data-tool]').forEach((button) => {
  button.addEventListener('click', () => {
    const tool = button.dataset.tool;
    sheet.dataset.annotation = tool;
    sheet.setAttribute('aria-label', `Illustrated creative brief. ${descriptions[tool]}`);
    document.querySelectorAll('[data-tool]').forEach((item) => item.setAttribute('aria-pressed', String(item === button)));
    annotationStatus.textContent = descriptions[tool];
  });
});
const toolButtons = [...document.querySelectorAll('[data-tool]')];
function moveExample(direction) {
  const selected = toolButtons.findIndex((button) => button.getAttribute('aria-pressed') === 'true');
  toolButtons[(selected + direction + toolButtons.length) % toolButtons.length].click();
}
document.querySelector('#previous-example').addEventListener('click', () => moveExample(-1));
document.querySelector('#next-example').addEventListener('click', () => moveExample(1));

const marquee = document.querySelector('.feature-marquee');
const marqueeButton = document.querySelector('.marquee-pause');
marqueeButton.addEventListener('click', () => {
  const paused = marquee.classList.toggle('is-paused');
  marqueeButton.setAttribute('aria-pressed', String(paused));
  marqueeButton.setAttribute('aria-label', paused ? 'Resume moving feature text' : 'Pause moving feature text');
  marqueeButton.textContent = paused ? '▷' : 'Ⅱ';
});

function enhanceDestinations() {
  const options = document.querySelector('.destination-options');
  const buttons = [...document.querySelectorAll('[data-destination]')];
  const panels = [...document.querySelectorAll('[data-destination-panel]')];
  const keys = ['local', 'drive', 'both'];
  if (!options || buttons.length !== keys.length || panels.length !== keys.length) return;
  const targets = buttons.map((button) => panels.find((panel) => panel.id === button.getAttribute('aria-controls')
    && panel.dataset.destinationPanel === button.dataset.destination));
  if (targets.some((target) => !target) || new Set(targets).size !== keys.length
      || keys.some((key) => !buttons.some((button) => button.dataset.destination === key))) return;
  const selected = buttons.findIndex((button) => button.getAttribute('aria-pressed') === 'true');
  if (selected < 0 || buttons.filter((button) => button.getAttribute('aria-pressed') === 'true').length !== 1) return;
  function select(index) {
    buttons.forEach((button, position) => button.setAttribute('aria-pressed', String(position === index)));
    targets.forEach((panel, position) => { panel.hidden = position !== index; });
  }
  buttons.forEach((button, index) => button.addEventListener('click', () => select(index)));
  options.addEventListener('keydown', (event) => {
    const index = buttons.indexOf(event.target);
    if (index < 0 || event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;

    let next;
    switch (event.key) {
      case 'ArrowLeft':
        next = (index + buttons.length - 1) % buttons.length;
        break;
      case 'ArrowRight':
        next = (index + 1) % buttons.length;
        break;
      case 'Home':
        next = 0;
        break;
      case 'End':
        next = buttons.length - 1;
        break;
      default:
        return;
    }

    event.preventDefault();
    select(next);
    buttons[next].focus();
  });
  select(selected);
  buttons.forEach((button) => { button.disabled = false; });
  options.hidden = false;
}
enhanceDestinations();

const menuToggle = document.querySelector('.menu-toggle');
const mobileNav = document.querySelector('#mobile-nav');
function closeMenu() {
  mobileNav.hidden = true;
  menuToggle.setAttribute('aria-expanded', 'false');
  menuToggle.setAttribute('aria-label', 'Open navigation');
}
menuToggle.addEventListener('click', () => {
  const open = menuToggle.getAttribute('aria-expanded') !== 'true';
  mobileNav.hidden = !open;
  menuToggle.setAttribute('aria-expanded', String(open));
  menuToggle.setAttribute('aria-label', open ? 'Close navigation' : 'Open navigation');
});
mobileNav.querySelectorAll('a').forEach((link) => link.addEventListener('click', closeMenu));
document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape' && !mobileNav.hidden) { closeMenu(); menuToggle.focus(); }
});
document.addEventListener('click', (event) => {
  if (!mobileNav.hidden && !event.target.closest('.site-header')) closeMenu();
});
window.matchMedia('(min-width: 761px)').addEventListener('change', (event) => { if (event.matches) closeMenu(); });
document.documentElement.classList.add('js');

if ('IntersectionObserver' in window) {
  const observer = new IntersectionObserver((entries) => {
    for (const entry of entries) if (entry.isIntersecting) {
      entry.target.classList.add('revealed');
      observer.unobserve(entry.target);
    }
  }, { threshold: 0.08 });
  document.querySelectorAll('[data-reveal]').forEach((element) => observer.observe(element));
  document.documentElement.classList.add('reveal-ready');
}

const scrubText = document.querySelector('.storage-detail');
const words = scrubText.textContent.trim().split(/\s+/);
scrubText.textContent = '';
words.forEach((word, index) => {
  const span = document.createElement('span');
  span.className = 'scrub-word';
  span.textContent = word;
  scrubText.append(span);
  if (index < words.length - 1) scrubText.append(document.createTextNode(' '));
});
const motion = gsap.matchMedia();
motion.add('(min-width: 1101px) and (prefers-reduced-motion: no-preference)', () => {
  ScrollTrigger.create({ trigger: '.originals', start: 'top 110px', end: 'bottom bottom-=80px', pin: '.original-copy', pinSpacing: false });
  gsap.from('.scrub-word', { opacity: 0.1, stagger: 0.08, ease: 'none', scrollTrigger: { trigger: '.storage-detail', start: 'top 88%', end: 'top 60%', scrub: 0.4 } });
});
document.fonts.ready.then(() => ScrollTrigger.refresh());

// Made by Sean Digital — www.seanguillermo.com
