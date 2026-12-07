/* nvreplay.js: plays Nimble Vim screens back as real text.

   Markup, written by the docs build: <figure class="nvr" data-clip="find-file" data-src="clips/find-file.js">
   holding a still of the clip's last screen, so the page reads without JavaScript. The clip's frame
   file loads when the figure comes near the screen (it calls NVR.add), then the still turns into a
   player. The clip plays once when it is mostly in view, and stops on its last screen; not when the
   reader's system asks for less motion.

   Watch: Space or k plays and pauses, Left and Right step, Home and End.
   Your turn: the clip waits for the keys shown; Tab leaves the player.
   Phones: the screen shows the part each step is about (the step's focus); Whole screen shows all. */
(function () {
  'use strict';
  const LH = 1.2; // row height in em; a cell is 1ch wide
  const CH = 1200 / 2048; // 1ch of the font in em
  const NARROW = 600; // px: below this the player shows each step's focus
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const clips = {};
  const waiting = {};

  function el(tag, cls, text) {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function decode(clip) {
    let prev = null;
    return clip.screens.map((s) => {
      const rows = s.rows ? s.rows : prev.map((r, y) => (s.d[y] ? s.d[y] : r));
      prev = rows;
      return { rows, cur: s.cur };
    });
  }

  function cells(run) { return run[3] === 2 ? 2 : [...run[1]].length; }

  function capLabel(p) { return p.label || p.key; }

  // Block characters as boxes: [position, size] layers of the text colour; shades at an opacity.
  const BLOCK_RE = /[\u2580-\u259f]/;
  const QUAD = { '▘': '1000', '▝': '0100', '▖': '0010', '▗': '0001', '▚': '1001', '▞': '0110', '▀': '1100',
    '▄': '0011', '▌': '1010', '▐': '0101', '█': '1111', '▙': '1011', '▛': '1110', '▜': '1101', '▟': '0111' };
  function blockLayers(c) {
    const o = c.codePointAt(0);
    const q = QUAD[c];
    if (q === '1111') return [['0 0', '100% 100%']];
    if (q === '1010') return [['0 0', '50% 100%']];
    if (q === '0101') return [['100% 0', '50% 100%']];
    if (q) {
      const out = [];
      if (q[0] === '1' && q[1] === '1') out.push(['0 0', '100% 50%']);
      else ['0 0', '100% 0'].forEach((p, k) => { if (q[k] === '1') out.push([p, '50% 50%']); });
      if (q[2] === '1' && q[3] === '1') out.push(['0 100%', '100% 50%']);
      else ['0 100%', '100% 100%'].forEach((p, k) => { if (q[k + 2] === '1') out.push([p, '50% 50%']); });
      return out;
    }
    if (o >= 0x2581 && o <= 0x2587) return [['0 100%', '100% ' + (o - 0x2580) * 12.5 + '%']];
    if (o >= 0x2589 && o <= 0x258f) return [['0 0', (0x2590 - o) * 12.5 + '% 100%']];
    if (o === 0x2594) return [['0 0', '100% 12.5%']];
    if (o === 0x2595) return [['100% 0', '12.5% 100%']];
    if (o === 0x2590) return [['100% 0', '50% 100%']];
    return [['0 0', '100% 100%']]; // shades: a full box at an opacity
  }
  function block(sp, c) {
    const layers = blockLayers(c);
    const shade = { '░': 25, '▒': 50, '▓': 75 }[c];
    const ink = shade ? 'color-mix(in srgb, currentColor ' + shade + '%, transparent)' : 'currentColor';
    sp.classList.add('k');
    sp.style.backgroundImage = layers.map(() => 'linear-gradient(' + ink + ',' + ink + ')').join(',');
    sp.style.backgroundPosition = layers.map((l) => l[0]).join(',');
    sp.style.backgroundSize = layers.map((l) => l[1]).join(',');
  }

  function mount(root, D) {
    const screens = decode(D);
    const F = D.frames;
    const S = D.steps;
    root.textContent = '';
    root.classList.add('live');
    root.style.setProperty('--cols', D.cols);
    root.style.setProperty('--rows', D.rows);
    root.tabIndex = 0;
    root.setAttribute('role', 'group');
    root.setAttribute('aria-roledescription', 'screen replay');
    root.setAttribute('aria-label', D.title + ': ' + S.length + ' steps. Space plays, arrow keys step.');

    const head = el('div', 'nvr-head');
    const chips = el('div', 'nvr-chips');
    const say = el('div', 'nvr-say');
    head.append(chips, say);

    const box = el('div', 'nvr-box');
    const term = el('div', 'nvr-term');
    term.setAttribute('aria-hidden', 'true');
    term.style.setProperty('--tb', D.dark[D.bg]);
    term.style.setProperty('--TB', D.light[D.bg]);
    box.appendChild(term);
    const rowEls = [];
    for (let y = 0; y < D.rows; y++) {
      const r = el('div', 'nvr-r');
      r.style.top = (y * LH) + 'em';
      term.appendChild(r);
      rowEls.push(r);
    }
    const cur = el('div', 'nvr-cur');
    term.appendChild(cur);

    const ctl = el('div', 'nvr-ctl');
    function button(label, cls, aria) {
      const b = el('button', cls, label);
      b.type = 'button';
      if (aria) b.setAttribute('aria-label', aria);
      return b;
    }
    const bPrev = button('◀', '', 'Previous step');
    const bPlay = button('Play', 'nvr-play');
    const bNext = button('▶', '', 'Next step');
    const scrub = el('input');
    scrub.type = 'range'; scrub.min = 0; scrub.max = F.length - 1; scrub.value = 0;
    scrub.setAttribute('aria-label', 'Position in the clip');
    const pos = el('span', 'nvr-pos');
    const bTurn = button('Your turn', 'nvr-turn');
    bTurn.setAttribute('aria-pressed', 'false');
    const bWhole = button('Whole screen', 'nvr-whole');
    bWhole.setAttribute('aria-pressed', 'false');
    const bSize = button('1:1', 'nvr-size', 'Actual size, scroll sideways');
    bSize.setAttribute('aria-pressed', 'false');
    ctl.append(bPrev, bPlay, bNext, scrub, pos, bTurn, bWhole, bSize);

    const live = el('div', 'nvr-live');
    live.setAttribute('aria-live', 'polite');
    const det = el('details', 'nvr-text');
    const pre = el('pre');
    det.append(el('summary', '', 'Screen as text'), pre);
    root.append(head, box, ctl, live, det);

    let i = 0, timer = null, turn = false, need = 0, tStep = 0, drawn = [], shownScreen = -1;
    let interacted = false, played = false;

    // ---- size: fit the width (CSS does it with container units), 1:1, or a step's focus on phones
    let narrow = false;
    function focusOf(step) {
      const f = S[step] && S[step].focus;
      return f || [0, 0, D.rows - 1, D.cols - 1];
    }
    function focusOn() { return narrow && bWhole.getAttribute('aria-pressed') !== 'true' && bSize.getAttribute('aria-pressed') !== 'true'; }
    function layout() {
      narrow = root.clientWidth < NARROW;
      root.classList.toggle('narrow', narrow);
      const w = box.clientWidth;
      const oneToOne = bSize.getAttribute('aria-pressed') === 'true';
      box.classList.toggle('scroll', oneToOne);
      if (!focusOn()) {
        term.style.fontSize = oneToOne ? '13px' : '';
        term.style.transform = '';
        box.style.height = '';
        return;
      }
      // every step's focus fills the width; the box keeps the tallest so the page does not jump
      let tallest = 0;
      S.forEach((_, n) => {
        const [t, l, b, r] = focusOf(n);
        const fs = Math.min(18, w / ((r - l + 1) * CH));
        tallest = Math.max(tallest, (b - t + 1) * LH * fs);
      });
      box.style.height = Math.ceil(tallest) + 'px';
      place();
    }
    function place(step) {
      if (!focusOn()) return;
      const [t, l, , r] = focusOf(step == null ? F[i][2] : step);
      const fs = Math.min(18, box.clientWidth / ((r - l + 1) * CH));
      term.style.fontSize = fs + 'px';
      // 0.6px more: the row above reaches that far into this one (see nvreplay.css)
      term.style.transform = 'translate(' + (-l * CH * fs) + 'px,' + (-t * LH * fs - (t ? 0.6 : 0)) + 'px)';
    }

    // ---- drawing
    function runSpans(run) {
      // block characters are drawn as boxes, so they join without seams; the rest as text
      if (run[3] === 2 || !BLOCK_RE.test(run[1])) return [runSpan(run, run[0], run[1], cells(run))];
      const out = [];
      let x = run[0];
      for (const m of run[1].matchAll(/█+|[\u2580-\u259f]|[^\u2580-\u259f]+/g)) {
        const t = m[0], n = [...t].length;
        const sp = runSpan(run, x, BLOCK_RE.test(t) ? '' : t, n);
        if (BLOCK_RE.test(t)) block(sp, t[0]);
        out.push(sp);
        x += n;
      }
      return out;
    }
    function runSpan(run, x, text, n) {
      const st = D.styles[run[2]];
      const sp = el('span', null, text);
      sp.style.left = x + 'ch';
      sp.style.width = n + 'ch';
      sp.style.setProperty('--f', D.dark[st[0]]);
      sp.style.setProperty('--F', D.light[st[0]]);
      if (st[1] !== D.bg) {
        sp.style.setProperty('--b', D.dark[st[1]]);
        sp.style.setProperty('--B', D.light[st[1]]);
      }
      if (st[2] & 1) sp.style.fontWeight = '700';
      if (st[2] & 2) sp.style.fontStyle = 'italic';
      if (st[2] & 4) sp.style.textDecoration = 'underline';
      if (st[2] & 8) sp.style.textDecoration = 'line-through';
      return sp;
    }
    function cellAt(rows, x, y) {
      for (const run of rows[y] || []) {
        const n = cells(run);
        if (x >= run[0] && x < run[0] + n) return [run[3] === 2 ? run[1] : [...run[1]][x - run[0]], D.styles[run[2]]];
      }
      return [' ', [0, D.bg, 0]];
    }
    function screenText(sc) {
      return sc.rows.map((runs) => {
        const line = Array(D.cols).fill(' ');
        runs.forEach((run) => {
          if (run[3] === 2) { line[run[0]] = run[1]; line[run[0] + 1] = ''; return; }
          [...run[1]].forEach((c, k) => { line[run[0] + k] = c; });
        });
        return line.join('').replace(/\s+$/, '');
      }).join('\n').replace(/\n+$/, '');
    }
    function drawScreen(s) {
      if (s === shownScreen) return;
      shownScreen = s;
      const sc = screens[s];
      sc.rows.forEach((runs, y) => {
        if (drawn[y] === runs) return;
        drawn[y] = runs;
        const r = rowEls[y];
        r.textContent = '';
        runs.forEach((run) => runSpans(run).forEach((sp) => r.appendChild(sp)));
      });
      const [x, y, v, shape] = sc.cur;
      cur.hidden = !v;
      if (v) {
        const [ch, st] = cellAt(sc.rows, x, y);
        cur.style.left = x + 'ch';
        cur.style.top = (y * LH) + 'em';
        cur.style.setProperty('--f', D.dark[st[0]]);
        cur.style.setProperty('--F', D.light[st[0]]);
        cur.style.setProperty('--b', D.dark[st[1]]);
        cur.style.setProperty('--B', D.light[st[1]]);
        cur.className = shape === 'bar' ? 'nvr-cur bar' : (shape === 'underline' ? 'nvr-cur under' : 'nvr-cur');
        cur.textContent = shape === 'block' || !shape ? ch : '';
      }
      pre.textContent = screenText(sc);
    }
    function drawChips(n, done) {
      const step = S[n];
      chips.textContent = '';
      let k = 0;
      step.chip.forEach((t) => {
        if (t.typed) {
          const span = el('span', 'nvr-typed');
          [...t.cap].forEach((c) => {
            const s = el('span', null, c);
            if (turn) s.className = k < done ? 'hit' : (k === done ? 'next' : '');
            span.appendChild(s); k++;
          });
          chips.appendChild(span);
          return;
        }
        // one cap per press, as the reader types them: ",m" is two caps, "Ctrl-p" one
        const n2 = step.press.slice(k).findIndex((p) => p.label === t.cap);
        const caps = n2 === 0 ? [t.cap] : [...t.cap];
        caps.forEach((c) => {
          const kb = el('kbd', null, c);
          if (turn) kb.className = k < done ? 'hit' : (k === done ? 'next' : '');
          chips.appendChild(kb); k++;
        });
      });
      say.textContent = step.say;
    }
    function announce(n, prefix) {
      const st = S[n];
      live.textContent = (prefix || ('Step ' + (n + 1) + ' of ' + S.length + '. ')) + 'Keys: ' +
        st.press.map(capLabel).join(' ') + '. ' + st.say;
    }
    function show(n, speak) {
      i = n;
      const f = F[i];
      drawScreen(f[0]);
      drawChips(f[2], 0);
      scrub.value = i;
      pos.textContent = 'step ' + (f[2] + 1) + ' of ' + S.length;
      place();
      if (speak) announce(f[2]);
    }

    // ---- watching
    function stop() { clearTimeout(timer); timer = null; bPlay.textContent = 'Play'; }
    function tick() {
      if (i >= F.length - 1) { stop(); return; }
      const step = F[i][2];
      show(i + 1, F[i + 1][2] !== step);
      if (i >= F.length - 1) { stop(); return; }
      timer = setTimeout(tick, F[i][1] * 1000);
    }
    function play() {
      if (turn) setTurn(false);
      if (timer) { stop(); return; }
      played = true;
      if (i >= F.length - 1) show(0, true);
      bPlay.textContent = 'Pause';
      timer = setTimeout(tick, F[i][1] * 1000);
    }
    function stepStart(n) { return F.findIndex((f) => f[2] === n); }
    function stepResult(n) { let r = 0; F.forEach((f, k) => { if (f[2] === n) r = k; }); return r; }
    function stepBy(d) {
      stop(); if (turn) setTurn(false);
      const n = F[i][2];
      if (d > 0) show(i < stepResult(n) ? stepResult(n) : Math.min(F.length - 1, stepResult(Math.min(n + 1, S.length - 1))), true);
      else show(i > stepStart(n) + 1 ? stepStart(n) : Math.max(0, stepStart(Math.max(0, n - 1))), true);
    }

    // ---- your turn: the screen before each step waits for each press of its keys
    function turnShow() {
      const startFrame = tStep === 0 ? 0 : stepResult(tStep - 1);
      i = startFrame; drawScreen(F[i][0]); scrub.value = i;
      need = 0; drawChips(tStep, 0);
      const st = S[tStep];
      if (st.note) say.textContent = st.note + ' ' + st.say;
      place(tStep);
      pos.textContent = 'your turn: step ' + (tStep + 1) + ' of ' + S.length;
      live.textContent = 'Your turn. Press ' + st.press.map((p) => p.any ? 'any key, for ' + p.label : capLabel(p)).join(' then ') + '.';
    }
    function setTurn(on) {
      turn = on; stop();
      bTurn.setAttribute('aria-pressed', on ? 'true' : 'false');
      root.classList.toggle('turn', on);
      if (on) { tStep = 0; turnShow(); root.focus({ preventScroll: true }); } else { show(i, false); }
    }
    function matches(p, e) {
      if (p.any) return true;
      if (p.ctrl) return e.ctrlKey && e.key.toLowerCase() === p.key;
      if (e.ctrlKey || e.metaKey || e.altKey) return false;
      if (p.shift && !e.shiftKey) return false;
      return e.key === p.key;
    }
    function turnKey(e) {
      const st = S[tStep];
      const p = st.press[need];
      if (!p) return;
      if (['Shift', 'Control', 'Alt', 'Meta', 'CapsLock'].includes(e.key)) return;
      e.preventDefault();
      if (!matches(p, e)) {
        say.textContent = 'Press ' + capLabel(p) + (p.ctrl ? ' (hold Ctrl)' : '') + '. ' + st.say;
        return;
      }
      const at = st.after[need];
      need++;
      if (need === st.press.length) {
        const r = at >= 0 ? at : stepResult(tStep);
        i = r; drawScreen(F[r][0]); scrub.value = r;
        drawChips(tStep, need);
        live.textContent = st.say;
        if (tStep + 1 < S.length) {
          tStep++;
          turnShow(); // the next step starts on this result screen
        } else {
          place(tStep);
          pos.textContent = 'done';
          setTimeout(() => { if (turn) say.textContent = 'Done. Press Your turn to go again, or Play to watch.'; }, 1400);
        }
        return;
      }
      if (at >= 0) { i = at; drawScreen(F[at][0]); scrub.value = at; }
      drawChips(tStep, need);
    }

    // ---- input
    function touch() { interacted = true; }
    root.addEventListener('keydown', (e) => {
      if (e.target !== root) return;
      touch();
      if (turn) { if (e.key === 'Tab') return; turnKey(e); return; }
      if (e.key === ' ' || e.key === 'k') { e.preventDefault(); play(); }
      else if (e.key === 'ArrowRight') { e.preventDefault(); stepBy(1); }
      else if (e.key === 'ArrowLeft') { e.preventDefault(); stepBy(-1); }
      else if (e.key === 'Home') { e.preventDefault(); stop(); show(0, true); }
      else if (e.key === 'End') { e.preventDefault(); stop(); show(F.length - 1, true); }
    });
    ctl.addEventListener('pointerdown', touch);
    bPlay.addEventListener('click', play);
    bPrev.addEventListener('click', () => stepBy(-1));
    bNext.addEventListener('click', () => stepBy(1));
    bTurn.addEventListener('click', () => { touch(); setTurn(!turn); });
    function toggle(b) {
      const on = b.getAttribute('aria-pressed') !== 'true';
      b.setAttribute('aria-pressed', on ? 'true' : 'false');
      layout();
    }
    bWhole.addEventListener('click', () => toggle(bWhole));
    bSize.addEventListener('click', () => toggle(bSize));
    scrub.addEventListener('input', () => { touch(); stop(); if (turn) setTurn(false); show(+scrub.value, false); });
    term.addEventListener('click', () => { touch(); root.focus({ preventScroll: true }); });

    new ResizeObserver(() => layout()).observe(root);
    layout();
    // start on the screen before the first key when the clip will play by itself, else on the
    // last screen, which shows what the clip is about
    const auto = !reduce.matches;
    show(auto ? 0 : F.length - 1, false);
    if (auto && 'IntersectionObserver' in window) {
      const io = new IntersectionObserver((entries) => {
        entries.forEach((en) => {
          if (!en.isIntersecting) return;
          io.disconnect();
          if (!interacted && !played && !reduce.matches) play();
        });
      }, { threshold: 0.6 });
      io.observe(box);
    }
    root.nvr = { play, stop, setTurn, show, frames: F.length };
  }

  // ---- loading: each clip's frame file when its figure comes near
  function load(root) {
    const id = root.dataset.clip;
    if (clips[id]) { mount(root, clips[id]); return; }
    (waiting[id] = waiting[id] || []).push(root);
    if (waiting[id].length > 1) return;
    const s = document.createElement('script');
    s.src = root.dataset.src;
    s.async = true;
    s.onerror = () => {
      (waiting[id] || []).forEach((r) => r.classList.add('failed'));
      delete waiting[id];
    };
    document.head.appendChild(s);
  }
  window.NVR = {
    add(D) {
      clips[D.id] = D;
      (waiting[D.id] || []).forEach((r) => mount(r, D));
      delete waiting[D.id];
    },
  };
  function init() {
    const all = [...document.querySelectorAll('.nvr[data-clip][data-src]')];
    if (!('IntersectionObserver' in window)) { all.forEach(load); return; }
    const io = new IntersectionObserver((entries) => {
      entries.forEach((en) => {
        if (!en.isIntersecting) return;
        io.unobserve(en.target);
        load(en.target);
      });
    }, { rootMargin: '600px 0px' });
    all.forEach((r) => io.observe(r));
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
