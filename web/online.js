/* Private-room transport. Never put a seat credential in a URL or the game. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const storageKey = 'breakfast-balls-online-v1';
  const query = new URLSearchParams(location.search);
  const inviteCode = query.get('room')?.toUpperCase();
  const invited = /^[A-Z0-9]{6}$/.test(inviteCode || '');
  let joining = invited;
  const golfers = ['Ernie Eggs', 'Thotty Scheffler', 'Rory Whacklroy', 'Ballin Morikowa', 'Jon Rahmlette', 'Bready Couples', 'Justin Thyme', 'Bubba Waffles', 'Bengal Benedict'];
  const bengalId = 8;
  const bengalKey = 'breakfast-balls-bengal-v1';
  const bengalCode = [5, 0, 6, 0, 5]; // Same order as BENGAL_CODE in game/hud.gd.
  const golferPicks = [];
  const golferProfiles = JSON.parse($('golfer-profiles')?.textContent || '[]');
  const statNames = ['Power', 'Accuracy', 'Touch', 'Putting', 'Composure'];
  const statHints = ['Full-shot carry', 'Full-swing forgiveness', 'Chip & pitch forgiveness', 'Putt forgiveness', 'Steadier pressure timing'];
  const modes = ['Stroke play', 'Skins', 'Pin Challenge'];
  const courses = JSON.parse($('courses').textContent);
  // Older saved rooms have no course_id. Augusta keeps the original key.
  const courseFor = (id = 'magnolia') => courses.find(entry => entry.id === id);
  for (const course of courses) $('online-course').add(new Option(course.name, course.id));
  let credentials = null;
  let room = null;
  let bridge = null;
  let bridgeReadyResolve;
  const bridgeReady = new Promise((resolve) => { bridgeReadyResolve = resolve; });
  let enginePromise = null;
  let appliedRevision = -1;
  let connected = false;
  let stopped = true;
  let busy = false;
  let inRequest = false;
  let starting = false;
  let actionQueue = [];
  let timer = null;
  let failures = 0;
  let transientMessage = '';
  let generation = 0;
  let warming = false;
  let finishedAt = 0;
  let reaction = null;
  let lastReaction = -Infinity;
  const seenCheers = new Set();
  const cheerButtons = [...$('online-reactions').querySelectorAll('button')];
  const turnTools = [$('online-cover'), $('online-reclaim')];
  const react = $('online-react');
  let reactionsOpen = false;

  function message(value = '', error = false) {
    $('online-message').textContent = value;
    $('online-message').dataset.error = String(error);
  }

  function saveCredentials(paused = false) {
    try {
      sessionStorage.setItem(storageKey, JSON.stringify({ ...credentials, paused }));
    } catch { message('Keep this tab open. Your browser could not save this session.', true); }
    try {
      if (credentials?.remember) {
        // Opening a new tab must never take control without a deliberate resume.
        localStorage.setItem(storageKey, JSON.stringify({ ...credentials, paused: true, expires: Date.now() + 86400000 }));
      } else {
        const other = JSON.parse(localStorage.getItem(storageKey) || 'null');
        if (other?.token === credentials.token) localStorage.removeItem(storageKey);
      }
    } catch {
      if (credentials?.remember) message('This browser can only remember your seat in this tab.', true);
    }
  }

  function command(value) {
    if (bridge) bridge(JSON.stringify(value));
  }

  function canAct() {
    return !!(credentials && connected && !stopped && !actionQueue.length && !starting && room?.status === 'playing' && credentials.seat === (room.coverSeat ?? room.snapshot?.player_index));
  }

  function portrait(index) {
    const image = document.createElement('img');
    image.className = 'golfer-portrait';
    image.loading = 'lazy';
    image.alt = '';
    image.src = `golfer-${Number(index)}.webp`;
    return image;
  }

  function renderRoster() {
    const roster = $('online-roster');
    const key = JSON.stringify([room.status, credentials.seat, room.seats]);
    if (roster.dataset.roster === key) return;
    roster.dataset.roster = key;
    roster.replaceChildren(...room.seats.map((seat, index) => {
      const item = document.createElement('li');
      const number = document.createElement('span');
      number.className = 'seat-number'; number.textContent = String(index + 1);
      const info = document.createElement('span'); info.className = 'seat-info';
      const name = document.createElement('strong'); name.textContent = seat.name;
      const golfer = document.createElement('small'); golfer.textContent = golfers[seat.golfer];
      info.append(name, golfer);
      const role = document.createElement('span'); role.className = 'seat-role';
      role.textContent = [index === credentials.seat ? 'You' : '', index === 0 ? 'Host' : ''].filter(Boolean).join(' · ');
      const presence = document.createElement('strong');
      const away = seat.presence === 'away';
      presence.textContent = away ? 'Away' : room.status === 'lobby' ? 'Ready' : 'Connected';
      presence.classList.toggle('away', away);
      role.append(presence);
      item.append(number, portrait(seat.golfer), info, role);
      if (room.status === 'lobby' && away && index !== credentials.seat && (credentials.seat === 0 || index === 0)) {
        const remove = document.createElement('button');
        remove.className = 'text-button'; remove.textContent = 'Free seat';
        remove.addEventListener('click', () => enqueue('remove', null, { target: index }));
        item.append(remove);
      }
      return item;
    }));
  }

  function showReactions(open) {
    const phone = window.BreakfastLaunch?.phoneLayout;
    const live = !stopped && room?.status === 'playing';
    react.hidden = !phone || !live;
    react.disabled = !connected;
    reactionsOpen = !!(open && !react.hidden && connected);
    react.setAttribute('aria-expanded', String(reactionsOpen));
    $('online-reactions').hidden = !live || (phone && !reactionsOpen);
  }

  function render() {
    const joined = !!(credentials && room && !stopped);
    const playing = joined && room.status !== 'lobby';
    $('online-title').textContent = playing ? 'Round details.' : joined ? 'Your group.' : invited ? 'Join your group' : 'Play online';
    $('online-setup').hidden = joined;
    $('online-lobby').hidden = !joined;
    $('online-resume-room').hidden = !(credentials && stopped);
    $('online-reset').hidden = !(credentials && stopped);
    if (credentials) $('online-resume-room').textContent = `Resume room ${credentials.code}`;
    $('online-forget').hidden = !playing;
    $('online-bar').hidden = !playing;
    if (document.documentElement.dataset.online !== String(playing)) {
      document.documentElement.dataset.online = String(playing);
      if (window.BreakfastLaunch?.state === 'playing') window.BreakfastLaunch.updateControls();
    }
    $('online-host').disabled = $('online-guest').disabled = busy;
    $('online-create').disabled = busy;
    $('online-join').disabled = busy;
    showReactions(reactionsOpen);
    if (!joined) return;
    // On phones keep turn recovery at the top of Room, even in landscape.
    const phone = window.BreakfastLaunch?.phoneLayout;
    const anchor = phone ? $('online-room-recover') : $('online-recover');
    if (anchor.parentElement !== turnTools[0].parentElement) anchor.before(...turnTools);
    const host = credentials.seat === 0;
    const live = room.status === 'playing';
    const finished = room.status === 'finished';
    const ready = room.seats.filter(s => s.presence !== 'away').length;
    const blocked = starting || !connected || !!actionQueue.length;
    $('online-room-code').textContent = room.code;
    $('online-bar-code').textContent = room.code;
    const config = room.config;
    const course = courseFor(config.course_id);
    const holes = routeHoles(course, config, room.snapshot?.round_holes);
    $('online-round-summary').textContent = [course.name, modes[config.mode], routeName(course, config),
      ...(holes ? scorecardTotals(holes, config.tees) : []), course.tees[config.tees] + ' tees'].join(' · ');
    renderRoster();
    $('online-start').hidden = playing || !host;
    $('online-start').disabled = ready < 2 || ready !== room.seats.length || blocked;
    $('online-rematch').hidden = !host || !finished;
    $('online-rematch').disabled = blocked;
    $('online-copy').hidden = playing;
    $('online-return').hidden = !playing;
    $('online-return').textContent = finished ? 'Back to results' : 'Back to the round';
    const rematchHint = host ? 'Choose Rematch to play again with this group.' : `Waiting for ${room.seats[0].name} to start a rematch.`;
    $('online-lobby-hint').textContent = finished ? rematchHint
      : live ? 'If someone is away, another player can cover their turn. Return from Play online to resume a saved seat.'
      : ready !== room.seats.length ? 'A golfer is away. Wait for them to return or free their seat.'
      : !host ? 'You’re in. Your host will start the round.'
      : ready < 2 ? 'Share your invite to bring a friend to the first tee.' : `${ready} golfers ready. Start when everyone is here.`;
    const owner = room.snapshot?.player_index;
    const controller = room.coverSeat ?? owner;
    const activeName = room.seats[owner]?.name;
    const covered = controller !== owner;
    const canSwitch = live && room.snapshot.state !== 'flight';
    const away = room.seats[controller]?.presence === 'away' && room.seats[owner]?.presence === 'away';
    $('online-cover').hidden = !(canSwitch && away && credentials.seat !== controller && credentials.seat !== owner);
    if (live) $('online-cover').textContent = `Cover ${activeName}’s turn`;
    $('online-reclaim').hidden = !(canSwitch && covered && credentials.seat === owner);
    $('online-cover').disabled = $('online-reclaim').disabled = blocked;
    for (const button of cheerButtons) button.disabled = !connected || performance.now() - lastReaction < 1100;
    let status = `Watching ${activeName}`;
    if (!connected) {
      status = failures > 4 ? 'Connection interrupted · retrying' : 'Reconnecting… your seat is saved';
      if (phone) status = 'Retrying…';
    } else if (transientMessage) status = phone ? 'See Room' : transientMessage;
    else if (starting) status = phone ? 'Loading…' : 'Opening the course…';
    else if (actionQueue.length) status = 'Saving…';
    else if (finished) {
      status = phone ? 'Finished' : 'Round complete';
      if (phone && !host) status = $('online-check').hidden ? `Waiting for ${room.seats[0].name}` : 'Rematch?';
    } else if (canAct()) status = covered ? `Covering ${activeName}` : 'Your turn';
    else if (away) status = `${activeName} is away`;
    else if (covered) status = `${room.seats[controller].name} covering` + (phone ? '' : ` ${activeName}`);
    if ($('online-bar-status').textContent !== status) $('online-bar-status').textContent = status;
    const shotAge = room.shotStartedAt ? Date.now() - (typeof room.shotStartedAt === 'number' ? room.shotStartedAt : Date.parse(room.shotStartedAt)) : 0;
    for (const button of [$('online-recover'), $('online-room-recover')]) {
      button.hidden = !(playing && connected && room.shotStartedAt && shotAge >= 60000);
      button.disabled = actionQueue.length > 0;
    }
    $('online-recovery-note').hidden = !(playing && room.shotStartedAt);
  }

  function inviteURL() {
    const url = new URL(location.href);
    url.search = ''; url.hash = ''; url.searchParams.set('room', credentials.code);
    return url.toString();
  }

  async function copyInvite() {
    try {
      await navigator.clipboard.writeText(inviteURL());
      $('announcement').textContent = 'Room invite copied.';
      message('Invite copied. Send it to your friends.');
      transientMessage = 'Invite copied'; render();
      setTimeout(() => { transientMessage = ''; render(); }, 2200);
    } catch {
      message(`Copy this invite link: ${inviteURL()}`);
    }
  }

  function schedule(delay) {
    clearTimeout(timer);
    if (stopped) return;
    // Avoid consuming the group's quota indefinitely on an idle scorecard.
    // A tab returning to the foreground or a rematch request wakes the loop.
    if (delay > 0 && connected && finishedAt && Date.now() - finishedAt > 300000 && !actionQueue.length) {
      $('online-check').hidden = credentials.seat === 0;
      render();
      return;
    }
    timer = setTimeout(tick, delay);
  }

  function pollDelay() {
    if (failures) return Math.min(10000, 1000 * 2 ** Math.min(failures - 1, 4));
    if (document.hidden || room?.status === 'finished') return 5000;
    return room?.status === 'lobby' ? 1500 : 1100;
  }

  function pollBody() {
    const body = { op: 'poll', revision: room?.revision };
    const state = window.__breakfastBallsState;
    if (canAct() && state?.state === 'aim' && state.online_revision === room.revision && state.online_can_act) {
      const { club, aim, spin, shot_style } = state;
      body.prep = { club, aim, spin, shot_style };
    }
    if (reaction !== null) {
      body.reaction = reaction;
      reaction = null;
    }
    return body;
  }

  function showCheers() {
    const current = new Set();
    for (const item of room.reactions || []) {
      current.add(item.id);
      if (seenCheers.has(item.id)) continue;
      seenCheers.add(item.id);
      const cheer = document.createElement('div');
      const sender = document.createElement('strong');
      sender.textContent = room.seats[item.seat].name;
      cheer.append(sender, cheerButtons[item.reaction].textContent);
      $('online-cheers').append(cheer);
      setTimeout(() => cheer.remove(), 3000);
    }
    for (const id of seenCheers) if (!current.has(id)) seenCheers.delete(id);
  }

  function warmCourse() {
    if (warming || window.BreakfastLaunch?.state !== 'idle') return;
    warming = true;
    for (const href of ['index.js', 'index.wasm', 'index.pck']) {
      const link = document.createElement('link');
      link.rel = 'preload'; link.href = href;
      link.as = href.endsWith('.js') ? 'script' : 'fetch';
      if (link.as === 'fetch') link.crossOrigin = 'anonymous';
      document.head.append(link);
    }
  }

  async function request(body) {
    const response = await fetch('/api/room', {
      method: 'POST', credentials: 'omit', cache: 'no-store',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body), signal: AbortSignal.timeout(12000),
    });
    let data;
    try { data = await response.json(); } catch { throw new Error('The clubhouse is not responding. Trying again…'); }
    if (!response.ok) {
      const error = new Error(data.message || 'The room request could not be completed.');
      error.status = response.status; error.room = data.room; error.code = data.error;
      throw error;
    }
    if (!data.left && !Number.isInteger(data.room?.revision)) throw new Error('The clubhouse returned an incomplete update. Trying again…');
    return data;
  }

  async function ensureEngine() {
    if (!enginePromise) enginePromise = (async () => {
      if ($('online-dialog').open) $('online-dialog').close();
      await window.BreakfastLaunch.start();
      if (window.BreakfastLaunch.state === 'error') throw new Error('The game could not open. Reload this tab to reconnect.');
      let timeout;
      try {
        await Promise.race([bridgeReady, new Promise((_, reject) => { timeout = setTimeout(() => reject(new Error('The game is taking too long to connect. Reload this tab to reconnect.')), 90000); })]);
      } finally { clearTimeout(timeout); }
    })();
    return enginePromise;
  }

  async function acceptRoom(next, selfAction = false) {
    const rematch = room?.status === 'finished' && next.status === 'playing';
    room = next;
    finishedAt = room.status === 'finished' ? finishedAt || Date.now() : 0;
    $('online-check').hidden = true;
    if (failures) message('');
    connected = true; failures = 0;
    if (room.notice) message(room.notice);
    render();
    if (room.status === 'lobby' || !room.snapshot) { warmCourse(); return; }
    await ensureEngine();
    if (stopped) return;
    if (rematch) {
      $('online-map').close();
      $('online-dialog').close();
      $('canvas').focus({ preventScroll: true });
    }
    const control = { revision: room.revision, canAct: canAct(), coverSeat: room.coverSeat ?? -1 };
    if (room.revision > appliedRevision && !selfAction) {
      command({ type: 'apply', ...control, seat: credentials.seat, snapshot: room.snapshot });
    } else if (!actionQueue.length) {
      command({ type: 'ack', ...control });
    }
    appliedRevision = room.revision;
    if (room.prep && !control.canAct && !actionQueue.length) command({ type: 'preview', ...control, prep: room.prep });
    if (room.status === 'playing') showCheers();
    else $('online-cheers').replaceChildren();
    render();
  }

  async function tick() {
    if (stopped || inRequest || !credentials) return;
    inRequest = true;
    const cycle = generation;
    const action = actionQueue[0];
    try {
      const response = await request({ code: credentials.code, token: credentials.token, ...(action || pollBody()) });
      if (cycle !== generation) return;
      if (Number.isInteger(response.seat) && credentials.seat !== response.seat) {
        credentials.seat = response.seat;
        saveCredentials();
      }
      if (action) actionQueue.shift();
      if (action?.op === 'start' || action?.op === 'rematch') starting = false;
      await acceptRoom(response.room, !!action?.snapshot && response.room.revision === action.revision + 1);
    } catch (error) {
      if (cycle !== generation) return;
      if (error.status && error.status < 500 && error.status !== 429) {
        actionQueue = []; starting = false;
        if (action?.op === 'start') {
          // A friend can join while the host downloads the game. If that
          // changes the lobby revision, let the host start with its new roster.
          command({ type: 'leave' });
          if (!$('online-dialog').open) $('online-dialog').showModal();
        }
        if (error.status === 401 || error.status === 404 || error.status === 410 || error.code === 'wrong_origin') {
          stopped = true; connected = false; command({ type: 'lock' });
          if (error.code !== 'wrong_origin') forgetSeat();
          message(`${error.message} Create or join another room.`, true);
          $('online-dialog').showModal();
          render();
        } else {
          message(error.message, true);
          transientMessage = error.message;
          setTimeout(() => { transientMessage = ''; render(); }, 4000);
          appliedRevision = -1;
          if (error.room) {
            await acceptRoom(error.room);
          } else {
            connected = false; command({ type: 'lock' });
          }
        }
      } else {
        connected = false; failures += 1;
        command({ type: 'lock' });
        message(action ? 'Connection interrupted. Reconnecting and checking whether your action arrived…' : 'Connection interrupted. Your seat is saved; reconnecting…', true);
        render();
      }
    } finally {
      inRequest = false;
      if (cycle === generation) schedule((actionQueue.length || reaction !== null) && !failures ? 0 : pollDelay());
    }
  }

  function enqueue(op, snapshot, options = {}) {
    if (stopped || !credentials || !room) return;
    if (actionQueue.length) return;
    const action = { op, actionId: crypto.randomUUID(), revision: room.revision, ...options };
    if (snapshot) action.snapshot = snapshot;
    actionQueue.push(action);
    command({ type: 'lock' }); render(); schedule(0);
  }

  // The lobby can open before Godot loads the clubhouse preferences.
  let bengalUnlocked = false;
  function showBengal() {
    if (bengalUnlocked) return;
    $('online-golfer').add(new Option(golfers[bengalId], String(bengalId)));
    bengalUnlocked = true;
  }

  try {
    if (localStorage.getItem(bengalKey) === '1') showBengal();
  } catch { /* Godot can still unlock this session when storage is disabled. */ }

  window.BreakfastOnline = Object.freeze({
    refreshLayout: render,
    get bengalUnlocked() { return bengalUnlocked; },
    unlockBengal() {
      showBengal();
      try { localStorage.setItem(bengalKey, '1'); } catch { /* Available in this tab. */ }
    },
    ready(callback) {
      if (typeof callback !== 'function') return;
      bridge = callback; bridgeReadyResolve();
    },
    emit(json) {
      let value;
      try { value = typeof json === 'string' ? JSON.parse(json) : json; } catch { return; }
      if (value?.action === 'request_rematch') { queueMicrotask(() => startRound(true)); return; }
      if (!value || !['start', 'rematch', 'shot', 'settle', 'advance', 'breakfast', 'next'].includes(value.action)) return;
      enqueue(value.action, value.snapshot);
    },
  });

  async function enterRoom(op) {
    if (busy) return;
    if (!$('online-name').reportValidity()) return;
    const code = $('online-code').value.trim().toUpperCase();
    if (op === 'join' && !/^[A-Z0-9]{6}$/.test(code)) { message('Enter the six-character code from your invite.', true); $('online-code').focus(); return; }
    busy = true; message(op === 'create' ? 'Reserving your tee time…' : 'Joining your foursome…'); render();
    try {
      const config = roundOptions();
      const data = await request({ op, code: op === 'join' ? code : undefined, name: $('online-name').value.trim().toUpperCase(), golfer: Number($('online-golfer').value), config: op === 'create' ? config : undefined, actionId: crypto.randomUUID() });
      credentials = { code: data.code || data.room.code, token: data.token, seat: data.seat, remember: $('online-remember').checked };
      if (!credentials.token || !Number.isInteger(credentials.seat)) throw new Error('Your seat could not be confirmed. Try again.');
      generation += 1; stopped = false; connected = true; failures = 0; appliedRevision = -1;
      message(''); saveCredentials();
      await acceptRoom(data.room);
      schedule(0);
    } catch (error) { message(error.message || 'Unable to join the room. Try again.', true); }
    finally { busy = false; render(); }
  }

  async function startRound(rematch = false) {
    if (stopped || !connected || starting || actionQueue.length || room?.status !== (rematch ? 'finished' : 'lobby') || credentials?.seat !== 0 || room.seats.length < 2) return;
    starting = true; render();
    try {
      await ensureEngine();
      if (stopped) return;
      if (credentials.seat !== 0 || room.seats.length < 2 || (!rematch && room.seats.some(s => s.presence === 'away'))) throw new Error('The lobby changed. Check the golfers before starting.');
      $('online-dialog').close();
      $('canvas').focus({ preventScroll: true });
      command({ type: rematch ? 'rematch' : 'start', seat: credentials.seat, seats: room.seats, config: room.config });
    } catch (error) {
      starting = false; message(error.message, true); $('online-dialog').showModal(); render();
    }
  }

  function forgetSeat() {
    try {
      const saved = JSON.parse(localStorage.getItem(storageKey) || 'null');
      if (saved?.token === credentials?.token) localStorage.removeItem(storageKey);
    } catch { /* Private browsing may disable persistent storage. */ }
    try { sessionStorage.removeItem(storageKey); } catch { /* No tab storage. */ }
    credentials = null;
  }

  async function leaveRoom(forget = false) {
    if (stopped || !credentials) return;
    stopped = true; generation += 1; clearTimeout(timer);
    actionQueue = []; command({ type: 'leave' });
    const body = { op: 'leave', code: credentials.code, token: credentials.token };
    if (forget || room?.status === 'lobby') forgetSeat();
    else saveCredentials(true);
    // Let an explicit lobby exit free its seat. If offline the server will
    // still mark the golfer away when their heartbeat expires.
    try { await Promise.race([request(body), new Promise(resolve => setTimeout(resolve, 2200))]); } catch { /* Leaving offline. */ }
    const url = new URL(location.href); url.searchParams.delete('room');
    location.replace(url.toString());
  }

  function openDialog() {
    if (!$('online-dialog').open) $('online-dialog').showModal();
    render();
    if (room) $('online-dialog').scrollTop = 0;
    if (!room && joining) $('online-name').focus({ preventScroll: true });
  }

  function roundOptions() {
    const mode = Number($('online-mode').value);
    const holes = mode === 2 ? 3 : Number($('online-holes').value);
    return {
      mode, holes, course_id: $('online-course').value,
      tees: mode === 2 ? 0 : Number($('online-tees').value), nine: Number($('online-nine').value),
      trio: mode !== 2 && holes === 3 && $('online-trio').value === '1',
    };
  }

  function routeName(course, config) {
    if (config.mode === 2) return 'Pins ' + course.challenge.map((index, i, pins) =>
      index + 1 + (pins.indexOf(index) === i ? '' : ' (alternate)')).join(', ');
    if (config.holes === 9) return config.nine ? 'Back nine' : 'Front nine';
    if (config.holes === 18) return '18 holes';
    return config.trio ? `${course.trio_name} · ${course.trio[0] + 1}–${course.trio[2] + 1}` : 'Random 3';
  }

  function routeHoles(course, config, drawn) {
    if (config.holes === 18) return course.holes;
    if (config.holes === 9) return course.holes.slice(config.nine * 9, config.nine * 9 + 9);
    const route = config.mode === 2 ? course.challenge : config.trio ? course.trio : drawn;
    return route?.map(index => course.holes[index]);
  }

  function scorecardTotals(holes, tees) {
    const total = field => holes.reduce((sum, hole) => sum + hole[field], 0);
    return ['Par ' + total(1), total(2 + tees).toLocaleString('en-US') + ' yd'];
  }

  function updateOptions() {
    const pin = $('online-mode').value === '2';
    $('online-holes').disabled = $('online-tees').disabled = pin;
    if (pin) { $('online-holes').value = '3'; $('online-tees').value = '0'; }
    const config = roundOptions();
    const course = courseFor(config.course_id);
    course.tees.forEach((name, index) => { $('online-tees').options[index].textContent = name + ' tees'; });
    $('online-nine-label').hidden = config.holes !== 9;
    $('online-trio-label').hidden = pin || config.holes !== 3;
    $('online-trio').options[1].textContent = course.trio_name;
    $('online-tees').parentElement.classList.toggle('online-wide', pin || config.holes === 18);
    // Random threes are drawn at tee-off. Show the full card until then.
    const holes = routeHoles(course, config) ?? course.holes;
    const label = holes.length === 18 ? 'Full course' : routeName(course, config);
    $('online-course-detail').textContent = [course.location, label, ...scorecardTotals(holes, config.tees),
      course.tees[config.tees]].join(' · ');
  }

  function showCourseMap(id) {
    const course = courseFor(id);
    $('online-map-title').textContent = course.name;
    $('online-map-guide').textContent = course.description;
    $('online-map-image').alt = course.name + ' 18-hole routing map';
    $('online-map-image').src = `course-${course.id}.png`;
    $('online-map').showModal();
  }

  function pickGolfer(event) {
    const selector = event.currentTarget;
    if (!bengalUnlocked) {
      golferPicks.push(Number(selector.value));
      if (golferPicks.length > bengalCode.length) golferPicks.shift();
      if (bengalCode.every((id, index) => golferPicks[index] === id)) {
        window.BreakfastOnline.unlockBengal();
        selector.value = String(bengalId);
        renderGolferStats(true);
        return;
      }
    }
    renderGolferStats();
  }

  function renderGolferStats(justUnlocked = false) {
    const id = Number($('online-golfer').value);
    const profile = golferProfiles[id];
    const panel = $('online-golfer-stats');
    const expanded = panel.querySelector('details')?.open ??
      (query.get('preview') !== 'phone' && !matchMedia('(max-width: 839px), (max-height: 640px)').matches);
    panel.replaceChildren();
    if (!profile) return;
    const heading = document.createElement('strong');
    heading.textContent = profile.archetype;
    const note = document.createElement('p');
    note.textContent = profile.notes.join(' ');
    const details = document.createElement('details');
    const summary = document.createElement('summary');
    details.open = expanded;
    details.append(summary);
    panel.append(portrait(id), heading, note, details);
    profile.ratings.forEach((rating, index) => {
      const row = document.createElement('div'); row.className = 'golfer-stat';
      const label = document.createElement('span'); label.textContent = statNames[index];
      const bar = document.createElement('span'); bar.className = 'golfer-stat-bar';
      bar.setAttribute('role', 'meter'); bar.setAttribute('aria-label', `${statNames[index]}: ${statHints[index]}`);
      bar.setAttribute('aria-valuemin', '0'); bar.setAttribute('aria-valuemax', '10'); bar.setAttribute('aria-valuenow', String(rating));
      const fill = document.createElement('span'); fill.style.width = `${rating * 10}%`; bar.append(fill);
      const value = document.createElement('span'); value.textContent = `${rating}/10`;
      const hint = document.createElement('small'); hint.textContent = statHints[index];
      row.append(label, bar, value, hint); details.append(row);
    });
    const total = profile.ratings.reduce((sum, rating) => sum + rating, 0);
    const caption = justUnlocked ? 'Secret golfer unlocked!' : id === bengalId ? 'Secret golfer' : 'Golfer stats';
    summary.textContent = `${caption} · ${total} points`;
  }

  function chooseRoomAction(join) {
    joining = join;
    $('online-host').setAttribute('aria-pressed', String(!join));
    $('online-guest').setAttribute('aria-pressed', String(join));
    $('online-course-options').hidden = join;
    $('online-code-options').hidden = !join;
    message('');
  }

  $('online-host').addEventListener('click', () => chooseRoomAction(false));
  $('online-guest').addEventListener('click', () => chooseRoomAction(true));
  $('club-online').addEventListener('click', openDialog);
  $('play-online').addEventListener('click', openDialog);
  $('online-preview').addEventListener('click', () => showCourseMap($('online-course').value));
  $('online-room-preview').addEventListener('click', () => showCourseMap(room.config.course_id));
  $('online-map-close').addEventListener('click', () => $('online-map').close());
  $('online-close').addEventListener('click', () => $('online-dialog').close());
  $('online-dialog').addEventListener('close', () => {
    if ($('online-map').open) $('online-map').close();
    golferPicks.length = 0;
    if (window.BreakfastLaunch?.state === 'playing') $('canvas').focus({ preventScroll: true });
    else $('play-online').focus({ preventScroll: true });
  });
  $('online-form').addEventListener('submit', (event) => {
    event.preventDefault();
    enterRoom(joining ? 'join' : 'create');
  });
  $('online-join').addEventListener('click', () => enterRoom('join'));
  $('online-name').addEventListener('input', () => { $('online-name').value = $('online-name').value.toUpperCase().replace(/[^A-Z]/g, '').slice(0, 5); });
  $('online-code').addEventListener('input', () => { $('online-code').value = $('online-code').value.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6); });
  $('online-code').addEventListener('keydown', (event) => { if (event.key === 'Enter') { event.preventDefault(); enterRoom('join'); } });
  $('online-course-options').addEventListener('change', updateOptions);
  $('online-golfer').addEventListener('change', pickGolfer);
  $('online-start').addEventListener('click', () => startRound());
  $('online-rematch').addEventListener('click', () => startRound(true));
  $('online-check').addEventListener('click', () => {
    finishedAt = 0; schedule(0);
    $('canvas').focus({ preventScroll: true });
  });
  $('online-copy').addEventListener('click', copyInvite);
  $('online-room-details').addEventListener('click', openDialog);
  $('online-return').addEventListener('click', () => $('online-dialog').close());
  $('online-leave').addEventListener('click', () => leaveRoom());
  $('online-lobby-leave').addEventListener('click', () => leaveRoom());
  $('online-forget').addEventListener('click', () => leaveRoom(true));
  $('online-reset').addEventListener('click', () => { forgetSeat(); message('Saved seat forgotten.'); render(); });
  for (const op of ['recover', 'room-recover', 'cover', 'reclaim']) {
    $(`online-${op}`).addEventListener('click', () => {
      enqueue(op === 'room-recover' ? 'recover' : op);
      $('online-dialog').close();
      $('canvas').focus({ preventScroll: true });
    });
  }
  react.addEventListener('click', () => showReactions(!reactionsOpen));
  function dismissReactions(event) {
    if (reactionsOpen && !event.target.closest('#online-react, #online-reactions')) showReactions(false);
  }
  document.addEventListener('pointerdown', dismissReactions);
  document.addEventListener('focusin', dismissReactions);
  document.addEventListener('keydown', event => {
    if (reactionsOpen && event.key === 'Escape') {
      event.preventDefault();
      showReactions(false);
      react.focus({ preventScroll: true });
    }
  });
  for (const button of cheerButtons) {
    button.addEventListener('pointerdown', event => event.preventDefault());
    button.addEventListener('click', () => {
      if (!connected || room?.status !== 'playing' || performance.now() - lastReaction < 1100) return;
      reaction = Number(button.dataset.reaction);
      lastReaction = performance.now();
      reactionsOpen = false;
      render(); schedule(0); setTimeout(render, 1100);
      $('online-dialog').close();
      $('canvas').focus({ preventScroll: true });
    });
  }
  $('online-resume-room').addEventListener('click', () => {
    stopped = false; connected = false; failures = 0; message('Reconnecting to your room…'); saveCredentials(); render(); schedule(0);
  });
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && !stopped) { finishedAt = 0; schedule(0); }
  });
  window.addEventListener('online', () => { if (!stopped) { failures = 0; schedule(0); } });
  window.addEventListener('offline', () => { connected = false; command({ type: 'lock' }); render(); });

  chooseRoomAction(invited);
  if (invited) {
    $('online-code').value = inviteCode;
    $('online-dialog').classList.add('invited');
    $('online-actions').hidden = true;
    $('online-code-label').textContent = 'Your room code';
  }
  for (const storage of ['sessionStorage', 'localStorage']) {
    try {
      const saved = JSON.parse(window[storage].getItem(storageKey) || 'null');
      if (!saved) continue;
      if (storage === 'localStorage' && !(saved.expires > Date.now())) {
        localStorage.removeItem(storageKey); continue;
      }
      if (!/^[A-Z0-9]{6}$/.test(saved.code) || typeof saved.token !== 'string' || !Number.isInteger(saved.seat) || (invited && inviteCode !== saved.code)) continue;
      credentials = { code: saved.code, token: saved.token, seat: saved.seat, remember: !!saved.remember };
      stopped = !!saved.paused || storage === 'localStorage';
      break;
    } catch { /* A fresh room remains available when browser storage is disabled. */ }
  }
  if (!stopped) {
    message('Reconnecting to your room…');
    setTimeout(() => { openDialog(); schedule(0); }, 0);
  } else if (invited) setTimeout(openDialog, 0);
  updateOptions();
  renderGolferStats();
  render();
})();
