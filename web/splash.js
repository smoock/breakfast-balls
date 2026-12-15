(() => {
  const app = document.getElementById('app');
  const motion = document.getElementById('motion');
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  function animate(enabled) {
    app.dataset.motion = enabled ? 'on' : 'off';
    motion.title = enabled ? 'Pause animation' : 'Play animation';
    motion.setAttribute('aria-label', motion.title);
  }
  animate(!reduced.matches);
  reduced.addEventListener('change', () => animate(!reduced.matches));
  motion.addEventListener('click', () => animate(app.dataset.motion !== 'on'));
  motion.hidden = false;

  // A tap on the scenery kicks up a little spray of gold. Keep just one burst.
  const scene = document.querySelector('.panorama');
  scene.addEventListener('pointerdown', event => {
    if (event.button !== 0 || app.dataset.motion !== 'on') return;
    const bounds = scene.getBoundingClientRect();
    const burst = document.createElement('div');
    burst.className = 'burst';
    burst.style.left = (event.clientX - bounds.left) + 'px';
    burst.style.top = (event.clientY - bounds.top) + 'px';
    for (let i = 0; i < 10; i++) {
      const mote = document.createElement('i');
      const angle = Math.PI * i / 5;
      const speed = 3 + Math.random() * 4;
      mote.style.setProperty('--x', Math.cos(angle) * speed + 'em');
      mote.style.setProperty('--y', (Math.sin(angle) * speed - 3) + 'em');
      burst.append(mote);
    }
    scene.querySelector('.burst')?.remove();
    scene.append(burst);
    burst.addEventListener('animationend', () => burst.remove(), { once: true });
  });
})();
