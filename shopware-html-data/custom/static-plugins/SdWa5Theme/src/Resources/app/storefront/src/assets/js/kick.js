// The 5 in the logo kicks like a bass drum: three bars when the homepage opens, and on every page while the mouse
// rests on the logo. The headline of the homepage swells with it. The speaker beside the logo opens and closes the box
// in which a visitor changes pattern, tempo, pitch and sound. Opening it turns the sound on, and the pattern repeats
// until the button in the box stops it, also while the box is closed. The parts come from layout/kick/kick.html.twig,
// and stay.js keeps the sound on from page to page.

const parts = document.importNode(document.querySelector('#sdwa5-kick').content, true);
const five = parts.querySelector('.sdwa5-logo-five');
const speaker = parts.querySelector('.sdwa5-kick-switch');
const box = parts.querySelector('.sdwa5-kick-box');
const play = parts.querySelector('.sdwa5-kick-play');
const link = document.querySelector('.header-logo-main-link');
const steps = [...box.querySelectorAll('[type="checkbox"]')];
const { tempo, pitch, distortion, squeeze, way, kick, wave } = box.elements;
const still = matchMedia('(prefers-reduced-motion: reduce)');
const wide = matchMedia('(min-width: 992px)');
const headline = () => document.querySelector('.sdwa5-hero-text h1'); // stay.js may have exchanged the page

link.append(five);
link.after(speaker);
document.querySelector('.header-row').after(box);
// What has to stay clear of the sticky header reads there how much the box adds to it.
const measure = () => document.documentElement.style.setProperty('--sdwa5-kick-h', `${box.offsetHeight}px`);
new ResizeObserver(measure).observe(box);

let next = 0; // the sixteenth to come, counted from the start of the pattern
let last = 0; // the sixteenth after which the 5 rests
let due = 0; // when the next one comes, in milliseconds on the clock below
let seen = 0; // when it is to be seen, on the clock of the page
let timer = 0;
let sound = null;
let press = null;
let lift = null;
let growl = null;
let push = null;
let ringing = null; // the volume of the kick before

// With the sound on its own clock leads, so the kicks stay even however long it runs.
const now = () => (sound ? sound.currentTime * 1000 : performance.now());
const sixteenth = () => 15000 / tempo.value;

// The note a kick ends on, in semitones from C0. The hard one ends an octave and a third above the deep one.
const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const note = () => Number(pitch.value) + (kick.value === 'hard' ? 15 : 0);
const hertz = () => 16.35 * 2 ** (note() / 12);

// A drum falls off fast at first and slowly at the end: ten heights, half a sixteenth apart.
const heights = Array.from({ length: 10 }, (_, half) => (half < 9 ? Math.exp(-half / 2.4) : 0));
const swell = heights.map(height => ({ transform: `scale(${1 + 0.06 * height})` }));
const fall = heights.map(height => ({ opacity: Math.min(1, height * 1.3), transform: `scale(${1 + 0.16 * height})` }));

function openSound() {
  sound = new AudioContext();
  sound.onstatechange = mark;
  ringing = null;
  press = new DynamicsCompressorNode(sound, { knee: 0, ratio: 20, attack: 0.003, release: 0.08 });
  lift = new GainNode(sound);
  growl = new BiquadFilterNode(sound, { type: 'peaking', frequency: 300 });
  push = new GainNode(sound);
  // Rounds the wave off hard. The overtones that brings are what the small speaker of a phone can play.
  const curve = Float32Array.from({ length: 4097 }, (_, index) => Math.tanh((index / 2048 - 1) * 128));
  press.connect(lift).connect(growl).connect(push).connect(new WaveShaperNode(sound, { curve }))
    .connect(new GainNode(sound, { gain: 0.5 })).connect(sound.destination);
  tune();
}

// Distortion lifts the tones around 300 Hz and pushes all of it harder into the rounding.
function tune() {
  growl.gain.value = 0.3 * distortion.value;
  push.gain.value = 2 ** (distortion.value / 20) / 32;
}

// The deep kick falls evenly over two octaves and a fifth. The bass a system plays is in that fall, and the click in
// the first milliseconds is for speakers that play none of it. The hard one drops three octaves at once and is over
// sooner. There are three ways to squeeze it: "pump" ducks it behind its first milliseconds and lets it swell up again
// for up to a beat, "press" holds down what is loud and lifts the rest, "filter" closes a ringing filter over it.
function drum(at) {
  const hard = kick.value === 'hard';
  const top = hertz() * (hard ? 8 : 6);
  const fallen = at + (hard ? 0.12 : 0.2);
  const [pumped, pressed, closed] = ['pump', 'press', 'filter']
    .map(name => (way.value === name ? squeeze.value / 100 : 0));
  const end = fallen + pumped * Math.max(0, at + 0.004 * sixteenth() - fallen);
  const tone = new OscillatorNode(sound, { type: wave.value, frequency: top, detune: hard ? 0 : 2000 });
  const volume = new GainNode(sound);
  const filter = new BiquadFilterNode(sound, { type: 'lowpass', Q: 24 * closed });
  tone.detune.setTargetAtTime(0, at, 0.008);
  tone.frequency.setValueAtTime(top, at);
  if (hard) tone.frequency.setTargetAtTime(hertz(), at, 0.018);
  else tone.frequency.exponentialRampToValueAtTime(hertz(), fallen);
  volume.gain.setValueAtTime(1, at + 0.02);
  volume.gain.exponentialRampToValueAtTime(0.04 ** pumped, at + 0.05);
  volume.gain.exponentialRampToValueAtTime(1, end);
  volume.gain.setTargetAtTime(0, end, 0.05);
  filter.frequency.setValueAtTime(20000 * 0.2 ** closed, at);
  filter.frequency.exponentialRampToValueAtTime(20000 * 0.0075 ** closed, at + 0.25);
  press.threshold.setValueAtTime(-48 * pressed, at);
  lift.gain.setValueAtTime(8 ** pressed, at);
  // It is one drum, so a new kick ends the one before, a swell that is still planned included.
  ringing?.gain.cancelScheduledValues(at).setTargetAtTime(0, at, 0.003);
  ringing = volume;
  tone.connect(volume).connect(filter).connect(pressed ? press : growl);
  tone.start(at);
  tone.stop(end + 0.5);
}

// Stops at once, so kicks that are planned but not to be seen yet are off as well.
function halt() {
  clearInterval(timer);
  [five, headline()].flatMap(part => part?.getAnimations() ?? [])
    .filter(planned => planned.startTime > performance.now())
    .forEach(planned => planned.cancel());
}

function move(count) {
  next += count;
  due += count * sixteenth();
  seen += count * sixteenth();
}

// Plans what comes within the next quarter of a second, because a timer alone is not exact enough for a rhythm.
function tick() {
  if (sound && !sound.currentTime) return; // the sound card is still waking up
  move(Math.max(0, Math.ceil((now() - due) / sixteenth())));
  while (next <= last && due < now() + 250) {
    const step = steps[next % steps.length];
    // The clock of the sound moves in small jumps, so the picture follows only when both are more than 40 ms apart.
    const heard = performance.now() + due - now() + (sound?.outputLatency || 0) * 1000;
    if (Math.abs(heard - seen) > 40) seen = heard;
    if (step.checked) {
      if (!still.matches) {
        five.animate(fall, 4.5 * sixteenth()).startTime = seen;
        const animation = headline()?.animate(swell, 4.5 * sixteenth());
        if (animation) animation.startTime = seen;
      }
      if (sound) drum(due / 1000);
    }
    if (sound) {
      step.animate([{ boxShadow: '0 0 0 2px currentColor' }, { boxShadow: '0 0 0 2px transparent' }], 2 * sixteenth())
        .startTime = seen;
    }
    move(1);
  }
  if (next > last) clearInterval(timer);
}

function run(from, until = Infinity, wait = 100) {
  halt();
  next = from;
  last = until;
  due = now() + wait;
  timer = setInterval(tick, 40);
  tick();
}

// Once a visitor has opened the box, the tab keeps all of it for a page that loads anew.
function keep() {
  const pattern = steps.map(step => step.checked);
  const chosen = Object.fromEntries(new FormData(box));
  sessionStorage.setItem('sdwa5-kick', JSON.stringify({ open: !box.hidden, on: !!sound, pattern, chosen }));
}

// Refuses when the sound is off again before the card is awake.
const wake = () => sound?.resume().catch(() => {});

// Button and speaker show whether there is sound, because a browser may hold it back and a phone may take it away.
// Whether the visitor wants it stands at the box, for stay.js.
function mark() {
  const isOn = sound?.state === 'running';
  play.setAttribute('aria-pressed', isOn);
  speaker.dataset.on = isOn;
  box.dataset.on = !!sound;
}

function turn(isOn) {
  if (!isOn) {
    halt();
    sound.close();
    sound = null;
  } else if (!sound) {
    openSound();
    run(0);
  }
  wake();
  mark();
}
play.addEventListener('click', () => turn(sound?.state !== 'running'));

function unfold(isOpen) {
  box.hidden = !isOpen;
  speaker.setAttribute('aria-expanded', isOpen);
  measure(); // the click that closes the box may lead to a heading at once
  // An iPhone sends a click on plain text only to what listens below the body. The content is another one on each page.
  if (isOpen) [...document.body.children].forEach(part => part.addEventListener('click', leave));
}

// In a narrow window the box covers half of the page, so a click beside it closes it.
function leave({ target }) {
  if (!wide.matches && !box.hidden && !target.closest('.sdwa5-kick-switch, .sdwa5-kick-box')) unfold(false);
}

speaker.addEventListener('click', () => {
  unfold(box.hidden);
  if (!box.hidden) turn(true);
  document.addEventListener('visibilitychange', keep);
});

function show() {
  box.elements.bpm.value = `${tempo.value} bpm`;
  box.elements.note.value = `${names[note() % 12]}${Math.floor(note() / 12)} · ${Math.round(hertz())} Hz`;
  box.elements.distorted.value = `${distortion.value} %`;
  box.elements.squeezed.value = `${squeeze.value} %`;
  if (sound) tune();
}
show();
box.addEventListener('input', show);
box.addEventListener('reset', () => setTimeout(show));

link.addEventListener('pointerenter', event => {
  if (!sound && event.pointerType === 'mouse') run(0);
});
link.addEventListener('pointerleave', () => {
  if (!sound) halt();
});

// Bars two to four and the kick the last roll lands on. They end within five seconds.
const opening = () => {
  if (!sound) run(16, steps.length, 600);
};
if (document.body.classList.contains('is-active-route-frontend-home-page')) {
  addEventListener('load', () => {
    if (document.hidden) document.addEventListener('visibilitychange', opening, { once: true });
    else opening();
  });
}

// Firefox and Safari let a page sound only after a click or a key on it. On the button that is left to its own click,
// which would find the sound on by then and stop it.
['pointerup', 'keydown'].forEach(name => addEventListener(name, ({ target }) => !play.contains(target) && wake()));

// A page that loads goes on with what the one before had. Only in a narrow window the box stays closed.
const kept = JSON.parse(sessionStorage.getItem('sdwa5-kick'));
if (kept) {
  document.addEventListener('visibilitychange', keep);
  steps.forEach((step, at) => { step.checked = kept.pattern[at]; });
  Object.entries(kept.chosen).forEach(([name, value]) => { box.elements[name].value = value; });
  show();
  unfold(kept.open && wide.matches);
  if (kept.on) turn(true);
}
