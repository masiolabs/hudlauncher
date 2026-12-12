// HUD Launcher landing: direction 7 "One key" (the mechanic) drawn with direction 8's look of the desktop and its
// windows, large and clear. 
//
// One huge key cap always shows the single next press of the tour: the trigger, then one letter, then the
// trigger again. The tour is 7's: H Left half, B Browser, L Right half, M Maximize, N Notes, D Dark mode, then it
// loops. Any bound key works while the HUD is open (free play); the cap keeps showing the tour's next key.
// The real HUD (drawn as design/readme-images/hud.js draws it) opens centred over a large drawn desktop, as it
// opens over your windows in the app. While it is open, a dashed outline on the desktop shows what the
// highlighted key will do: where the front window goes, or which window comes forward.
// The HUD holds only commands the app has (public/Sources/Core/Window/WindowCommand.swift and the README).
//
// State lives in S; every change goes through render().
//
// Hash states, for screenshots. Each one replays inputs through the same handlers, with ⌥S as the trigger
// (in memory only, nothing saved) and no autoplay:
//   #state=start           first visit, nothing pressed yet
//   #state=pick            the trigger picker, recording
//   #state=refused         the picker after ⌘W: refused, with the reason
//   #state=picked          the picker accepted ⌃Space
//   #state=hud-open        the trigger pressed: the HUD is open over the desktop, the cap shows H
//   #state=after-h         then H: Notes on the left half, the cap shows the trigger again
//   #state=hud-b           then the trigger again: the cap shows B
//   #state=after-l         trigger B, trigger L: Browser on the right half
//   #state=hud-m           ... then the trigger: the cap shows M, the outline shows the whole screen
//   #state=after-m         ... trigger M: Browser maximized
//   #state=after-n         ... trigger N: Notes in front of the maximized Browser
//   #state=trigger-again   the trigger pressed twice at once (the "press the key alone" reply)
//   #state=no-command      HUD open, then Q (no command)
//   #state=modifier-held   HUD open, then ⌥H (the modifier still held)
//   #state=closed-key      HUD closed, then H
//   #state=free-c          HUD open, then C (off the tour): Calendar opens; the cap still shows H
//   #state=shot            HUD open, then 4: the screenshot area flashes (caught mid-flash)
//   #state=after-d         the whole tour, D last: the page turns to the other look
//   #state=playing         "Play it for me" started (a screenshot catches its first steps)
(() => {
  'use strict';

  // ---------------------------------------------------------------------------------------------------------
  // Keys and combos (as in 7-one-key)
  // ---------------------------------------------------------------------------------------------------------
  const DEFAULT = { code: 'KeyS', ctrl: false, alt: true, shift: false, meta: false };
  const MODS = new Set(['ShiftLeft', 'ShiftRight', 'AltLeft', 'AltRight', 'ControlLeft', 'ControlRight', 'MetaLeft', 'MetaRight', 'CapsLock', 'Fn']);
  const NAMED = { Space: 'Space', ArrowLeft: '←', ArrowRight: '→', ArrowUp: '↑', ArrowDown: '↓', Tab: 'Tab', Enter: 'Return',
    Escape: 'esc', Backspace: '⌫', Delete: '⌦', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\',
    Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/', Backquote: '`' };
  const ARROW_WORDS = { '←': 'left', '→': 'right', '↑': 'up', '↓': 'down' };

  const keyLabel = (code) => {
    if (/^Key[A-Z]$/.test(code)) return code.slice(3);
    if (/^Digit\d$/.test(code)) return code.slice(5);
    if (/^F\d{1,2}$/.test(code)) return code;
    return NAMED[code] || code.replace(/^Numpad/, 'Num ');
  };
  const modSyms = (k) => (k.ctrl ? '⌃' : '') + (k.alt ? '⌥' : '') + (k.shift ? '⇧' : '') + (k.meta ? '⌘' : '');
  const modWords = (k) => [k.ctrl && 'ctrl', k.alt && 'opt', k.shift && 'shift', k.meta && 'cmd'].filter(Boolean);
  const caps = (k) => modSyms(k) + keyLabel(k.code);
  const hasMods = (k) => k.ctrl || k.alt || k.shift || k.meta;
  const same = (a, b) => a.code === b.code && a.ctrl === b.ctrl && a.alt === b.alt && a.shift === b.shift && a.meta === b.meta;
  const kbd = (t, cls) => `<kbd${cls ? ` class="${cls}"` : ''}>${t}</kbd>`;
  // In running text: the cap, then the words in parentheses (brand book, section 3). A lone key needs no words.
  const said = (k) => {
    const l = keyLabel(k.code);
    if (!hasMods(k)) return kbd(l);
    return `${kbd(caps(k))} (${modWords(k).concat(ARROW_WORDS[l] || l).join('+')})`;
  };

  // Combos the browser keeps for itself: the page never sees them, or must not take them.
  const BROWSER_KEEPS = { KeyW: 'it closes this tab', KeyT: 'it opens a tab', KeyN: 'it opens a window', KeyQ: 'it quits the browser',
    KeyL: 'it goes to the address bar', KeyR: 'it reloads the page', KeyH: 'it hides the browser', KeyM: 'it minimizes the window',
    Tab: 'it switches apps', Space: 'it opens Spotlight', Backquote: 'it switches windows', Comma: "it opens the browser's settings",
    BracketLeft: 'it goes back', BracketRight: 'it goes forward' };
  function refusal(k) {
    if (k.code === 'Escape') return `${kbd('esc')} closes the HUD, so it cannot be the trigger.`;
    let why = null;
    if (k.meta && BROWSER_KEEPS[k.code]) why = BROWSER_KEEPS[k.code];
    else if (k.meta && /^Digit[1-9]$/.test(k.code)) why = 'it switches tabs';
    else if (k.ctrl && k.code === 'Tab') why = 'it switches tabs';
    if (why) return `${said(k)} stays with the browser (${why}), so this page cannot use it. In the app it works.`;
    const fkey = /^F\d{1,2}$/.test(k.code);
    if (!hasMods(k) && !fkey) return `${kbd(keyLabel(k.code))} by itself is a typing key: it would stop typing in every app. Add ⌃, ⌥ or ⌘.`;
    if (k.shift && !k.ctrl && !k.alt && !k.meta && !fkey) return `${kbd(caps(k))} types a character. Add ⌃, ⌥ or ⌘.`;
    return null;
  }

  // ---------------------------------------------------------------------------------------------------------
  // The demo's HUD set: single keys only, generic apps (brand book, section 10), commands the app has
  // ---------------------------------------------------------------------------------------------------------
  const PLACE = { left: [0, 0, 0.5, 1], right: [0.5, 0, 0.5, 1], max: [0, 0, 1, 1] };
  const APPS = { title: 'Apps', items: [
    { key: 'B', name: 'Browser', icon: 'Browser', act: 'app' }, { key: 'N', name: 'Notes', icon: 'Notes', act: 'app' },
    { key: 'T', name: 'Terminal', icon: 'Terminal', act: 'app' }, { key: 'C', name: 'Calendar', icon: 'Calendar', act: 'app' } ] };
  const WINS = { title: 'Windows', items: [
    { key: 'H', name: 'Left half', glyph: 'left', act: 'left' }, { key: 'L', name: 'Right half', glyph: 'right', act: 'right' },
    { key: 'M', name: 'Maximize', glyph: 'maximize', act: 'max' } ] };
  const SET_FULL = [APPS, WINS,
    { title: 'Shortcuts', items: [ { key: '4', name: 'Screenshot area', act: 'shot' }, { key: 'Space', name: 'Play / pause', act: 'music' } ] },
    { title: 'Shell', items: [ { key: 'D', name: 'Dark mode', act: 'dark' } ] }];
  const SET_SMALL = [APPS, WINS];   // phone: fewer sections, never a smaller panel
  const TOUR = ['H', 'B', 'L', 'M', 'N', 'D'];

  // ---------------------------------------------------------------------------------------------------------
  // The HUD: copied from design/readme-images/hud.js (same constants and colour derivation). Changes: app icons
  // are generic inline SVG; one row can be "hot" (tinted row, filled cap); rows carry data-key for clicks.
  // ---------------------------------------------------------------------------------------------------------
  const SYS = "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', Arial, sans-serif";
  const ICONS = {
    Browser: ['#4a78d6', '<circle cx="8" cy="8" r="4.3" fill="none" stroke="#fff" stroke-width="1.1"/><path d="M3.7 8h8.6M8 3.7c-2.1 2.4-2.1 6.2 0 8.6M8 3.7c2.1 2.4 2.1 6.2 0 8.6" fill="none" stroke="#fff" stroke-width="1"/>'],
    Notes: ['#f1f1f4', '<path d="M4.5 5.4h7M4.5 8h7M4.5 10.6h4.4" stroke="#6f6d80" stroke-width="1.2" stroke-linecap="round"/>'],
    Terminal: ['#2a2933', '<path d="M4.4 5.7l2.5 2.3-2.5 2.3M8.5 10.5h3.2" fill="none" stroke="#ececf2" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round"/>'],
    Calendar: ['#f1f1f4', '<path d="M.9 4.3A3.4 3.4 0 0 1 4.3.9h7.4a3.4 3.4 0 0 1 3.4 3.4v1.3H.9z" fill="#c9505a"/><rect x="4" y="7.6" width="2.6" height="2.6" rx=".6" fill="#6f6d80"/><rect x="9.4" y="7.6" width="2.6" height="2.6" rx=".6" fill="#6f6d80"/>'],
  };
  const appIcon = (n, s) => `<svg width="${s}" height="${s}" viewBox="0 0 16 16" aria-hidden="true"><rect x=".5" y=".5" width="15" height="15" rx="3.8" fill="${ICONS[n][0]}" stroke="rgba(0,0,0,.2)"/>${ICONS[n][1]}</svg>`;
  const TRAY = (color, s) => `<svg width="${s}" height="${s}" viewBox="0 0 18 18" fill="none" aria-hidden="true" style="flex:none">
    <path d="M9.6 2.5 H4.7 A3.2 3.2 0 0 0 1.5 5.7 V12.3 A3.2 3.2 0 0 0 4.7 15.5 H11.3 A3.2 3.2 0 0 0 14.5 12.3 V8.4" stroke="${color}" stroke-width="1.5" stroke-linecap="round"/>
    <rect x="4.2" y="6.6" width="3.2" height="2.8" rx="0.8" fill="${color}" fill-opacity="0.45"/>
    <rect x="4.2" y="10.4" width="3.2" height="2.8" rx="0.8" fill="${color}" fill-opacity="0.45"/>
    <rect x="8.2" y="10.4" width="3.2" height="2.8" rx="0.8" fill="${color}" fill-opacity="0.45"/>
    <path d="M9.2 8.8 L16 2 M12 2 H16 V6" stroke="${color}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>`;

  const HUD = (() => {
    const Lc = { padding: 16, labelHeight: 14, labelGap: 6, rowHeight: 28, columnGap: 14, footerGap: 10, footerHeight: 32 };
    const Mc = { inset: 6, gap: 8, iconSize: 16, trailing: 10, minCol: 120, maxCol: 260 };
    const ctx = document.createElement('canvas').getContext('2d');
    const measure = (text, font) => { ctx.font = font; return ctx.measureText(text).width; };
    const hex = (h, a) => { const v = parseInt(h.replace('#', ''), 16); return `rgba(${(v >> 16) & 255},${(v >> 8) & 255},${v & 255},${a})`; };
    const lum = (h) => { const v = parseInt(h.replace('#', ''), 16);
      const lin = (c) => (c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4));
      return 0.2126 * lin(((v >> 16) & 255) / 255) + 0.7152 * lin(((v >> 8) & 255) / 255) + 0.0722 * lin((v & 255) / 255); };
    const capFont = `600 12px ${SYS}`, nameFont = `500 13px ${SYS}`;
    const capWidth = (t) => Math.max(24, Math.ceil(measure(t, capFont)) + 12);
    function glyph(cmd, color) {
      const o = `<rect x="0.5" y="0.5" width="15" height="11" rx="2" fill="none" stroke="${color}" stroke-width="1"/>`;
      const f = (x, y, w, h, r) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r || 1}" fill="${color}" fill-opacity="0.9"/>`;
      const i = { x: 2.5, y: 2.5, w: 11, h: 7 };
      const body = { left: o + f(i.x, i.y, i.w / 2, i.h), right: o + f(i.x + i.w / 2, i.y, i.w / 2, i.h), maximize: o + f(i.x, i.y, i.w, i.h),
        top: o + f(i.x, i.y, i.w, i.h / 2), bottom: o + f(i.x, i.y + i.h / 2, i.w, i.h / 2) }[cmd];
      return `<svg width="16" height="12" viewBox="0 0 16 12" aria-hidden="true">${body}</svg>`;
    }
    function render(sections, theme, hotKey) {
      const light = lum(theme.background) > 0.4;
      const P = { bg: theme.background, text: theme.text, label: theme.accent, key: theme.keyCap,
        border: hex(theme.text, light ? 0.12 : 0.10), line: hex(theme.text, light ? 0.10 : 0.08) };
      const cols = sections.map((s) => {
        const cw = Math.max(...s.items.map((it) => capWidth(it.key)));
        const nw = Math.max(...s.items.map((it) => measure(it.name, nameFont)));
        const icons = s.items.some((it) => it.icon || it.glyph);
        const w = Math.min(Mc.maxCol, Math.max(Mc.minCol, Mc.inset + cw + Mc.gap + (icons ? Mc.iconSize + Mc.gap : 0) + Math.ceil(nw) + Mc.trailing));
        return { s, cw, w, icons };
      });
      const tallest = Math.max(...sections.map((s) => s.items.length));
      const rowsTop = Lc.padding + Lc.labelHeight + Lc.labelGap;
      const sepTop = rowsTop + tallest * Lc.rowHeight + Lc.footerGap;
      let x = Lc.padding, html = '';
      for (const c of cols) {
        html += `<div style="position:absolute;left:${x + Mc.inset}px;top:${Lc.padding}px;height:${Lc.labelHeight}px;font:600 10.5px ${SYS};line-height:${Lc.labelHeight}px;letter-spacing:0.7px;color:${P.label}">${c.s.title.toUpperCase()}</div>`;
        c.s.items.forEach((it, n) => {
          const top = rowsTop + n * Lc.rowHeight, hot = hotKey === it.key;
          const cap = `<div style="position:absolute;left:${Mc.inset}px;top:4px;width:${c.cw - 1}px;height:19px;border-radius:5px;background:${hot ? P.key : hex(P.key, light ? 0.10 : 0.11)};border:1px solid ${hot ? P.key : hex(P.key, light ? 0.45 : 0.34)};box-sizing:border-box;display:flex;align-items:center;justify-content:center;font:${capFont};color:${hot ? P.bg : P.key}">${it.key}</div>`;
          const ix = Mc.inset + c.cw + Mc.gap;
          let icon = '';
          if (it.icon) icon = `<div style="position:absolute;left:${ix}px;top:6px;width:16px;height:16px;display:flex">${appIcon(it.icon, 16)}</div>`;
          if (it.glyph) icon = `<div style="position:absolute;left:${ix}px;top:8px;width:16px;height:12px;display:flex">${glyph(it.glyph, P.label)}</div>`;
          const nx = c.icons ? ix + Mc.iconSize + Mc.gap : ix;
          html += `<div class="hud-row" role="button" data-key="${it.key}" aria-label="${it.key}: ${it.name}" style="position:absolute;left:${x}px;top:${top}px;width:${c.w}px;height:${Lc.rowHeight}px;border-radius:7px;${hot ? `background:${hex(P.text, 0.09)}` : ''}">${cap}${icon}<div style="position:absolute;left:${nx}px;top:0;height:28px;font:${nameFont};line-height:28px;color:${P.text};white-space:nowrap">${it.name}</div></div>`;
        });
        x += c.w + Lc.columnGap;
      }
      const width = x - Lc.columnGap + Lc.padding, height = sepTop + 1 + Lc.footerHeight, fy = sepTop + 1;
      const footerFont = `500 11px ${SYS}`;
      html += `<div style="position:absolute;left:0;top:${sepTop}px;width:${width}px;height:1px;background:${P.line}"></div>`;
      html += `<div style="position:absolute;left:${Lc.padding + Mc.inset}px;top:${fy}px;height:${Lc.footerHeight}px;display:flex;align-items:center;gap:6px;font:${footerFont};color:${P.label}">${TRAY(P.label, 13)}HUD Launcher</div>`;
      html += `<div style="position:absolute;right:${Lc.padding + Mc.inset}px;top:${fy}px;height:${Lc.footerHeight}px;display:flex;align-items:center;gap:5px;font:${footerFont};color:${P.label}"><span style="display:inline-flex;align-items:center;justify-content:center;height:15px;min-width:19px;padding:0 4px;box-sizing:border-box;border-radius:4px;border:1px solid ${hex(P.label, 0.35)};background:${hex(P.label, 0.10)};font:600 10px ${SYS}">esc</span>close</div>`;
      return `<div class="hud-panel" role="group" aria-label="The HUD" style="position:relative;width:${width}px;height:${height}px;background:${P.bg};border-radius:14px;box-shadow:0 0 0 1px ${P.border} inset, 0 24px 70px rgba(0,0,0,.45), 0 4px 14px rgba(0,0,0,.25)">${html}</div>`;
    }
    const THEMES = { dark: { background: '#1c1a2b', accent: '#9a98b5', keyCap: '#9be7b0', text: '#ececf2' },     // Ink
                     light: { background: '#f3f3f6', accent: '#6f6d80', keyCap: '#17703c', text: '#1c1a2b' } };  // Paper
    return { render, THEMES };
  })();

  // ---------------------------------------------------------------------------------------------------------
  // The drawn desktop: an ordinary overlapping arrangement. Rectangles are fractions of the area under the menu
  // bar; drawn at DESK.w x DESK.h and scaled to fit.
  // ---------------------------------------------------------------------------------------------------------
  const DESK = { w: 880, h: 520, phoneH: 600 };
  const START = {
    Browser: { r: [0.04, 0.06, 0.54, 0.68], open: true }, Terminal: { r: [0.10, 0.55, 0.38, 0.40], open: true },
    Notes: { r: [0.55, 0.12, 0.38, 0.66], open: true }, Calendar: { r: [0.27, 0.10, 0.46, 0.64], open: false },
  };
  const START_ORDER = ['Calendar', 'Browser', 'Terminal', 'Notes'];   // last = front
  const BODY = {
    Notes: '<div class="nb"><b>Today</b><p>Standup at 10:30</p><p>Reply to Sam</p><p>Book the flights</p><p>Water the plants</p><p>Call the bank</p></div>',
    Terminal: '<div class="tm">~ $ make test<br>42 tests passed<br>~ $ git push<br>~ $</div>',
    Calendar: `<div class="cal">${'<i></i>'.repeat(10)}<i class="today"></i>${'<i></i>'.repeat(24)}</div>`,
    Browser: '<div class="br"><div class="url"></div><div class="blk a"></div><div class="r"><div class="blk"></div><div class="blk"></div><div class="blk"></div></div></div>',
  };
  const SHOT = [0.22, 0.18, 0.44, 0.46];
  const freshWins = () => JSON.parse(JSON.stringify(START));

  // ---------------------------------------------------------------------------------------------------------
  // State: one object
  // ---------------------------------------------------------------------------------------------------------
  const mq = (q) => window.matchMedia(q);
  const MQ = { dark: mq('(prefers-color-scheme: dark)'), phone: mq('(max-width: 600px)'), still: mq('(prefers-reduced-motion: reduce)') };
  const S = {
    trigger: null,          // the visitor's trigger {code, ctrl, alt, shift, meta}; null = not picked yet (⌥S shown)
    mode: 'idle',           // 'idle' (HUD closed) | 'hud' (open) | 'pick' (recording a trigger)
    openedAt: 0,
    warned19: false,        // the "press the key alone" reply is given once
    held: null,             // modifiers held while recording
    guide: 0,               // position in the tour
    trail: { k: 'start' },  // the line above the cap
    reply: '',              // the worded reply box (HTML)
    look: null,             // 'dark' | 'light' set by D for the session; null = the system's look
    wins: freshWins(), order: START_ORDER.slice(), music: null, shot: false, raised: null,
    playing: false, playId: 0, lit: false, touched: false, pointer: 'mouse',
  };
  const E = {};   // elements

  const trig = () => S.trigger || DEFAULT;
  const lookNow = () => S.look || (MQ.dark.matches ? 'dark' : 'light');
  const hudSet = () => (MQ.phone.matches ? SET_SMALL : SET_FULL);
  const itemFor = (key) => hudSet().flatMap((s) => s.items).find((it) => it.key === key) || null;
  const tourKeys = () => TOUR.filter((k) => itemFor(k));
  const guided = () => { const t = tourKeys(); return itemFor(t[S.guide % t.length]); };
  const front = () => S.order.filter((n) => S.wins[n].open).slice(-1)[0];
  const store = { get(k, area) { try { return JSON.parse(window[area].getItem(k)); } catch (e) { return null; } },
                  set(k, v, area) { try { window[area].setItem(k, JSON.stringify(v)); } catch (e) { /* private mode: keep it in memory */ } } };

  // ---------------------------------------------------------------------------------------------------------
  // Actions (as in 7-one-key). Window moves act on the front window, as in the app.
  // ---------------------------------------------------------------------------------------------------------
  const ACT = {
    app(it) {
      const w = S.wins[it.name], was = w.open, wasFront = front() === it.name;
      w.open = true; S.order = S.order.filter((n) => n !== it.name).concat(it.name);
      S.raised = wasFront ? null : it.name;
      return was ? (wasFront ? `${it.name} is already in front.` : `${it.name} is in front.`) : `${it.name} opened.`;
    },
    left() { return place(PLACE.left, 'Left half, done.'); },
    right() { return place(PLACE.right, 'Right half, done.'); },
    max() {
      const w = S.wins[front()];
      if (w.prev) { w.r = w.prev; w.prev = null; return 'Restored to its size before.'; }
      w.prev = w.r; w.r = PLACE.max.slice(); return 'Maximized.';
    },
    shot() {
      S.shot = true; setTimeout(() => { S.shot = false; render(); }, 900);
      return 'Screenshot area: in the app the crosshair comes up.';
    },
    music() { S.music = S.music === 'Playing' ? 'Paused' : 'Playing'; return `Play / pause: ${S.music.toLowerCase()}.`; },
    dark() {
      S.look = lookNow() === 'dark' ? 'light' : 'dark'; store.set('hudl.look', S.look, 'sessionStorage');
      return S.look === 'dark' ? 'Dark mode, done.' : 'Dark mode off.';
    },
  };
  function place(r, phrase) { const w = S.wins[front()]; w.r = r.slice(); w.prev = null; return phrase; }

  function openHud() { S.mode = 'hud'; S.openedAt = Date.now(); S.trail = { k: 'open' }; S.reply = ''; }
  function pressTrigger() {
    if (S.mode !== 'hud') { openHud(); return render(); }
    const quick = Date.now() - S.openedAt < 1500;
    S.mode = 'idle'; S.trail = { k: 'closed' }; S.reply = '';
    if (quick && !S.warned19) {
      S.warned19 = true;
      S.reply = `That closed the HUD. The trigger opens and closes it; to run a command, press its key alone. Open it again, then press ${kbd(guided().key)} by itself.`;
    }
    render();
  }
  function closeHud() { S.mode = 'idle'; S.trail = { k: 'esc' }; S.reply = ''; render(); }
  function runItem(it) {
    S.reply = '';
    const phrase = ACT[it.act](it);
    const t = tourKeys();
    let done = false;
    if (it.key === t[S.guide % t.length]) { S.guide += 1; done = S.guide % t.length === 0; }
    S.mode = 'idle'; S.trail = { k: 'did', text: phrase, done };
    render();
    S.raised = null;
  }
  function shake() {
    const p = E.hud.querySelector('.hud-panel');
    if (p && !MQ.still.matches && p.animate) {
      p.animate([{ transform: 'translateX(0)' }, { transform: 'translateX(-6px)' }, { transform: 'translateX(5px)' },
        { transform: 'translateX(-3px)' }, { transform: 'translateX(0)' }], { duration: 260, easing: 'ease-out' });
    }
  }

  // Trigger picker
  function openPicker(first) {
    stopPlay();
    S.mode = 'pick'; S.held = null; S.trail = { k: 'pick' };
    S.reply = first ? `First, pick your trigger: press the key combo you want to open the HUD with, or use ${said(DEFAULT)}.` : '';
    render();
  }
  function setTrigger(k, message) {
    S.trigger = { code: k.code, ctrl: k.ctrl, alt: k.alt, shift: k.shift, meta: k.meta };
    store.set('hudl.trigger', S.trigger, 'localStorage');
    S.mode = 'idle'; S.held = null; S.trail = { k: 'start' };
    S.reply = message ? `Your trigger is ${said(S.trigger)}. Press it to open the HUD.` : '';
  }
  function record(k) {
    if (k.code === 'Escape' && S.trigger && !hasMods(k)) { S.mode = 'idle'; S.trail = { k: 'start' }; S.reply = ''; return render(); }
    const no = refusal(k);
    if (no) { S.held = null; S.reply = no; return render(); }
    setTrigger(k, true); render();
  }

  // ---------------------------------------------------------------------------------------------------------
  // Input: keys (real or replayed) and clicks share these handlers. handleKey returns true when it used the key.
  // ---------------------------------------------------------------------------------------------------------
  const onControl = () => { const a = document.activeElement; return !!a && /^(BUTTON|A|INPUT|TEXTAREA)$/.test(a.tagName); };
  const TYPING = /^(Key[A-Z]|Digit\d|F\d{1,2})$/;
  function handleKey(k) {
    if (MODS.has(k.code)) { if (S.mode === 'pick') { S.held = hasMods(k) ? k : null; render(); } return false; }
    if (S.mode === 'pick') { record(k); return true; }
    if (!S.trigger) {
      if (k.meta || k.ctrl || !TYPING.test(k.code)) return false;   // leave browser shortcuts, scrolling and Tab alone
      if (same(k, DEFAULT)) { setTrigger(DEFAULT, false); pressTrigger(); return true; }
      openPicker(true); return true;
    }
    if (same(k, S.trigger)) { pressTrigger(); return true; }
    const label = keyLabel(k.code), it = itemFor(label), g = guided();
    const tryNext = `Try ${kbd(g.key)}, ${g.name}.`;
    if (S.mode === 'hud') {
      if (k.code === 'Escape') { closeHud(); return true; }
      if (k.code === 'Tab') return false;
      if (hasMods(k)) {
        const held = modWords(k), syms = modSyms(k), is = held.length > 1 ? 'are' : 'is';
        S.reply = it
          ? `${kbd(caps(k))} is not ${kbd(label)}: ${kbd(syms)} (${held.join('+')}) ${is} still held. Let go, then press ${kbd(label)} by itself.`
          : `${kbd(caps(k))}: ${kbd(syms)} (${held.join('+')}) ${is} still held. In the HUD a command is one key alone. ${tryNext}`;
        render(); shake(); return true;
      }
      if (it) { runItem(it); return true; }
      S.reply = `${kbd(label)} has no command in this HUD, so nothing happens. ${tryNext}`;
      render(); shake(); return true;
    }
    if (!hasMods(k) && it && TYPING.test(k.code)) {
      S.reply = `The HUD is closed, so ${kbd(label)} does nothing here; in the app it types as usual. Press ${said(S.trigger)} first.`;
      render();
    }
    return false;
  }
  function onKeyDown(e) {
    const k = { code: e.code, ctrl: e.ctrlKey, alt: e.altKey, shift: e.shiftKey, meta: e.metaKey };
    if (!MODS.has(k.code)) noteInput();
    if (e.repeat) { if (S.mode !== 'idle' || (S.trigger && same(k, S.trigger))) e.preventDefault(); return; }
    if ((k.code === 'Enter' || k.code === 'Space') && S.mode !== 'hud' && onControl()) return;   // let buttons work
    if (handleKey(k)) e.preventDefault();
  }
  function onKeyUp(e) {
    if (S.mode === 'pick' && MODS.has(e.code)) {
      const k = { code: e.code, ctrl: e.ctrlKey, alt: e.altKey, shift: e.shiftKey, meta: e.metaKey };
      S.held = hasMods(k) ? k : null; render();
    }
  }
  function onCap() {
    if (S.mode === 'pick') return;
    if (!S.trigger) {
      setTrigger(DEFAULT, false); pressTrigger();
      if (S.pointer !== 'touch') { S.reply = `Your trigger here is ${said(DEFAULT)}. To use your own, Change trigger….`; render(); }
      return;
    }
    if (S.mode === 'hud') runItem(guided()); else pressTrigger();
  }
  function onHudClick(e) {
    const row = e.target.closest('.hud-row');
    if (row && S.mode === 'hud') runItem(itemFor(row.dataset.key));
  }
  function noteInput() { S.touched = true; if (S.playing) stopPlay(); }


  // ---------------------------------------------------------------------------------------------------------
  // Play it for me (and the 8 s autoplay). With reduced motion: one press per click, no autoplay.
  // ---------------------------------------------------------------------------------------------------------
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  async function press(id, fn) {
    S.lit = true; render();
    await wait(450);
    if (id !== S.playId) return false;
    S.lit = false; fn();
    await wait(1500);
    return id === S.playId;
  }
  async function play() {
    const id = ++S.playId;
    Object.assign(S, { playing: true, mode: 'idle', guide: 0, reply: '', trail: { k: 'start' }, look: null, wins: freshWins(),
      order: START_ORDER.slice(), music: null });
    render();
    await wait(700);
    for (const key of tourKeys()) {
      if (!(await press(id, pressTrigger))) return;
      if (!(await press(id, () => runItem(itemFor(key))))) return;
    }
    if (id === S.playId) { S.playing = false; render(); }
  }
  function stopPlay() { if (!S.playing) return; S.playId += 1; S.playing = false; S.lit = false; render(); }
  function onPlay() {
    S.touched = true;
    if (MQ.still.matches) { if (S.mode === 'pick') return; if (S.mode === 'hud') runItem(guided()); else pressTrigger(); return; }
    if (S.playing) stopPlay(); else play();
  }

  // ---------------------------------------------------------------------------------------------------------
  // Render: the one path from S to the page
  // ---------------------------------------------------------------------------------------------------------
  const CAP_FONT = [0.54, 0.4, 0.31, 0.24, 0.2, 0.17];   // letter size per number of characters on the cap
  const pct = (r) => `left:${r[0] * 100}%;top:${r[1] * 100}%;width:${r[2] * 100}%;height:${r[3] * 100}%`;
  function trailHtml() {
    const t = S.trail;
    if (t.k === 'open') return `${kbd(caps(trig()), 'done')}<span>opened the HUD. Now:</span>`;
    if (t.k === 'did') return `<span>${t.text}${t.done ? ' That was the tour.' : ''} Again:</span>`;
    if (t.k === 'closed') return '<span>The trigger closed the HUD. Again:</span>';
    if (t.k === 'esc') return `${kbd('esc', 'done')}<span>closed the HUD. Again:</span>`;
    if (t.k === 'pick') return '<span>Pick your trigger:</span>';
    return '<span>First, the trigger:</span>';
  }
  // What the highlighted key will do, drawn as a dashed outline on the desktop (null: nothing to outline)
  function preview(g) {
    const f = front(), w = S.wins[f];
    if (g.act === 'app') return S.wins[g.name].r;
    if (g.act === 'left') return PLACE.left;
    if (g.act === 'right') return PLACE.right;
    if (g.act === 'max') return w.prev || PLACE.max;
    if (g.act === 'shot') return SHOT;
    return null;
  }
  function render() {
    const root = document.documentElement;
    if (S.look) root.dataset.look = S.look; else delete root.dataset.look;
    const open = S.mode === 'hud', pick = S.mode === 'pick', g = guided(), tap = S.pointer === 'touch' || MQ.phone.matches;

    E.trail.innerHTML = trailHtml();
    const label = pick ? (S.held ? modSyms(S.held) : '?') : open ? g.key : caps(trig());
    E.cap.textContent = label;
    E.cap.style.setProperty('--f', CAP_FONT[Math.min([...label].length, 6) - 1]);
    E.cap.classList.toggle('rec', pick);
    E.cap.classList.toggle('lit', S.lit);
    E.cap.setAttribute('aria-label', pick ? 'Recording your trigger' : open ? `${g.key}: ${g.name}` : `${caps(trig())}: open the HUD`);
    E.name.textContent = pick ? 'Press your trigger' : open ? g.name : 'Open the HUD';
    E.sub.innerHTML = pick ? 'Any key combo, like ⌥S or ⌃Space. It opens and closes the HUD.'
      : MQ.phone.matches ? '· tap the key'
      : open ? `Press it by itself, or ${tap ? 'tap' : 'click'} the key.`
      : `Press ${said(trig())}, or ${tap ? 'tap' : 'click'} the key.`;
    E.pickRow.hidden = !pick;
    E.actions.hidden = pick;
    E.useDefault.innerHTML = `Use ${said(DEFAULT)}`;
    E.cancel.hidden = !S.trigger;
    E.reply.innerHTML = S.reply;
    E.reply.hidden = !S.reply;
    E.play.textContent = MQ.still.matches ? 'Show the next press' : S.playing ? 'Stop' : 'Play it for me';

    // The HUD, centred over the desktop
    E.hud.innerHTML = open ? HUD.render(hudSet(), HUD.THEMES[lookNow()], g.key) : '';

    // The desktop
    const f = front();
    S.order.forEach((n, z) => {
      const w = S.wins[n], el = E.wins[n];
      el.hidden = !w.open;
      el.style.cssText = `${pct(w.r)};z-index:${z + 1}`;
      el.classList.toggle('front', n === f);
      el.classList.toggle('raised', n === S.raised && !MQ.still.matches);
    });
    const ghost = open ? preview(g) : null;
    E.ghost.classList.toggle('on', !!ghost);
    if (ghost) E.ghost.style.cssText = pct(ghost);
    E.shot.classList.toggle('on', S.shot);
    E.shot.style.cssText = pct(SHOT);
    E.app.textContent = f;
    E.music.textContent = S.music ? (S.music === 'Playing' ? '▶ Playing' : '❚❚ Paused') : '';
    E.tray.classList.toggle('on', open);
    E.tray.innerHTML = TRAY(lookNow() === 'dark' ? '#ececf2' : '#1c1a2b', 17);
    const fr = S.wins[f].r, where = fr[2] === 1 ? ', maximized' : fr[2] === 0.5 ? (fr[0] ? ', on the right half' : ', on the left half') : '';
    E.desk.setAttribute('aria-label', `A drawn desktop: ${f} in front${where}.`);
    fit();
  }

  // Scale the drawn desktop to the scene's width (on a phone a taller desktop, so the HUD fits over it).
  function fit() {
    const h = MQ.phone.matches ? DESK.phoneH : DESK.h;
    const s = Math.min(1, E.scene.clientWidth / DESK.w) || 1;
    E.deskIn.style.width = `${DESK.w}px`; E.deskIn.style.height = `${h}px`; E.deskIn.style.transform = `scale(${s})`;
    E.desk.style.width = `${Math.round(DESK.w * s)}px`; E.desk.style.height = `${Math.round(h * s)}px`;
  }

  // ---------------------------------------------------------------------------------------------------------
  // Setup
  // ---------------------------------------------------------------------------------------------------------
  function buildDesk() {
    const wins = START_ORDER.map((n) => `<div class="w" data-win="${n}"><div class="tb"><i></i><i></i><i></i><span>${n}</span></div>${BODY[n]}</div>`).join('');
    E.desk.innerHTML = `<div class="desk-in"><div class="mbar"><b class="app"></b><span>File</span><span>Edit</span><span>View</span><span>Window</span><span>Help</span><span class="sp"></span><span class="music"></span><span class="tray"></span><span>Fri 11 Dec&nbsp;&nbsp;10:24</span></div><div class="wa">${wins}<div class="ghost"></div><div class="shot"></div></div></div>`;
    E.deskIn = E.desk.querySelector('.desk-in');
    E.wins = {};
    E.desk.querySelectorAll('[data-win]').forEach((el) => { E.wins[el.dataset.win] = el; });
    E.app = E.desk.querySelector('.app'); E.music = E.desk.querySelector('.music');
    E.tray = E.desk.querySelector('.tray'); E.ghost = E.desk.querySelector('.ghost'); E.shot = E.desk.querySelector('.shot');
  }
  function copyButtons() {
    document.querySelectorAll('button[data-copy]').forEach((b) => b.addEventListener('click', () => {
      const text = document.getElementById(b.dataset.copy).textContent;
      const done = () => { b.textContent = 'Copied'; setTimeout(() => { b.textContent = 'Copy'; }, 1500); };
      const fallback = () => {
        const r = document.createRange(); r.selectNodeContents(document.getElementById(b.dataset.copy));
        const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(r);
        try { if (document.execCommand('copy')) done(); } catch (e) { /* the text stays selected for ⌘C */ }
      };
      if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(done, fallback); else fallback();
    }));
  }
  const K = (code, mods) => Object.assign({ code, ctrl: false, alt: false, shift: false, meta: false }, mods || {});
  const SCRIPT_KEYS = { H: K('KeyH'), B: K('KeyB'), L: K('KeyL'), M: K('KeyM'), N: K('KeyN'), D: K('KeyD'), Q: K('KeyQ'), C: K('KeyC'), 4: K('Digit4') };
  function replay(state) {
    const seq = (s) => s.split(' ').forEach((c) => handleKey(c === '*' ? S.trigger : SCRIPT_KEYS[c]));
    if (state === 'start') return;
    if (state === 'pick') return openPicker(false);
    if (state === 'refused') { openPicker(false); return handleKey(K('KeyW', { meta: true })); }
    if (state === 'picked') { openPicker(false); handleKey(K('Space', { ctrl: true })); return; }
    if (state === 'playing') return void play();
    S.trigger = DEFAULT;   // in memory only
    const scripts = { 'hud-open': '*', 'after-h': '* H', 'hud-b': '* H *', 'after-l': '* H * B * L', 'hud-m': '* H * B * L *',
      'after-m': '* H * B * L * M', 'after-n': '* H * B * L * M * N', 'trigger-again': '* *', 'no-command': '* Q',
      'closed-key': 'H', 'free-c': '* C', shot: '* 4', 'after-d': '* H * B * L * M * N * D' };
    if (state === 'modifier-held') { seq('*'); handleKey(K('KeyH', { alt: true })); return; }
    if (scripts[state]) seq(scripts[state]);
  }

  function init() {
    E.trail = document.getElementById('trail'); E.cap = document.getElementById('bigcap');
    E.name = document.getElementById('cap-name'); E.sub = document.getElementById('cap-sub');
    E.pickRow = document.getElementById('pickrow'); E.useDefault = document.getElementById('use-default');
    E.cancel = document.getElementById('pick-cancel'); E.reply = document.getElementById('reply');
    E.play = document.getElementById('play'); E.actions = document.getElementById('actions');
    E.hud = document.getElementById('hudslot'); E.desk = document.getElementById('desk'); E.scene = document.getElementById('scene');
    buildDesk(); copyButtons();

    const hash = (location.hash.match(/state=([\w-]+)/) || [])[1];
    if (!hash) {
      const t = store.get('hudl.trigger', 'localStorage');
      if (t && typeof t.code === 'string') S.trigger = K(t.code, { ctrl: !!t.ctrl, alt: !!t.alt, shift: !!t.shift, meta: !!t.meta });
      const look = store.get('hudl.look', 'sessionStorage');
      if (look === 'dark' || look === 'light') S.look = look;
    }

    document.addEventListener('keydown', onKeyDown);
    document.addEventListener('keyup', onKeyUp);
    document.addEventListener('pointerdown', (e) => { S.pointer = e.pointerType || 'mouse'; if (!E.play.contains(e.target)) noteInput(); });
    document.addEventListener('wheel', () => noteInput(), { passive: true });
    document.addEventListener('touchmove', () => noteInput(), { passive: true });
    E.cap.addEventListener('click', onCap);
    E.hud.addEventListener('click', onHudClick);
    E.play.addEventListener('click', onPlay);
    document.getElementById('change-trigger').addEventListener('click', () => openPicker(false));
    E.useDefault.addEventListener('click', () => { setTrigger(DEFAULT, true); render(); });
    E.cancel.addEventListener('click', () => { S.mode = 'idle'; S.trail = { k: 'start' }; S.reply = ''; render(); });
    Object.values(MQ).forEach((m) => m.addEventListener('change', render));
    window.addEventListener('resize', fit);

    render();
    if (hash) { replay(hash); render(); return; }
    if (!MQ.still.matches) setTimeout(() => { if (!S.touched && !S.playing) play(); }, 8000);
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init); else init();
})();
