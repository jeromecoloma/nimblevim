/* pages.js: the light and dark switch (remembered across pages) and the sidebar's mark on the
   section in view. The pages work without it. */
(function () {
  const root = document.documentElement;
  const btn = document.getElementById('themebtn');
  function cur() { return root.dataset.theme || (matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark'); }
  function label() {
    const other = cur() === 'light' ? 'dark' : 'light';
    btn.textContent = other;
    btn.setAttribute('aria-label', 'Switch to ' + other + ' colours');
  }
  if (btn) {
    btn.hidden = false;
    btn.addEventListener('click', () => {
      root.dataset.theme = cur() === 'light' ? 'dark' : 'light';
      try { localStorage.setItem('nvdocs-theme', root.dataset.theme); } catch (e) {}
      label();
    });
    label();
  }
  // the overview video: its still links to the mp4; a click plays it in place instead
  document.querySelectorAll('.ov-link').forEach(a => a.addEventListener('click', e => {
    e.preventDefault();
    const v = document.createElement('video');
    v.className = 'ov-video';
    v.src = a.getAttribute('href');
    v.poster = a.querySelector('img').getAttribute('src');
    v.width = 1920; v.height = 1080;
    v.controls = true; v.muted = true; v.playsInline = true;
    v.setAttribute('aria-label', a.querySelector('img').alt);
    a.replaceWith(v);
    v.focus();
    v.play().catch(() => {});
  }));
  const links = [...document.querySelectorAll('.side a[href^="#"]')];
  if (!links.length || !('IntersectionObserver' in window)) return;
  const heads = links.map(a => document.getElementById(a.getAttribute('href').slice(1))).filter(Boolean);
  const seen = new Set();
  function mark() {
    let on = null;
    for (const h of heads) if (h.getBoundingClientRect().top < innerHeight * 0.35) on = h;
    for (const a of links) a.classList.toggle('on', on !== null && a.getAttribute('href') === '#' + on.id);
  }
  const io = new IntersectionObserver(es => { es.forEach(e => e.isIntersecting ? seen.add(e.target) : seen.delete(e.target)); mark(); });
  heads.forEach(h => io.observe(h));
  addEventListener('scroll', mark, { passive: true });
  mark();
})();
