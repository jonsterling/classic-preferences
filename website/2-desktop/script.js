// Preferences Classic — small enhancements. The page works without this file.
(function () {
  'use strict';

  /* Menu bar clock -------------------------------------------------------- */
  var clock = document.querySelector('.menubar__clock');
  if (clock && window.Intl) {
    var locale = document.documentElement.lang || undefined;  // the page's language, set by build.py
    var day = new Intl.DateTimeFormat(locale, { weekday: 'short' });
    var time = new Intl.DateTimeFormat(locale, { hour: 'numeric', minute: '2-digit' });
    var tick = function () {
      var now = new Date();
      clock.textContent = day.format(now) + ' ' + time.format(now);
    };
    tick();
    setInterval(tick, 15000);
  }

  /* App menu: close on Escape, outside click, or after choosing an item ---- */
  var appmenu = document.querySelector('.appmenu');
  if (appmenu) {
    var summary = appmenu.querySelector('summary');
    document.addEventListener('click', function (e) {
      if (appmenu.open && !appmenu.contains(e.target)) appmenu.open = false;
    });
    appmenu.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && appmenu.open) {
        appmenu.open = false;
        summary.focus();
      }
    });
    appmenu.querySelectorAll('a').forEach(function (a) {
      a.addEventListener('click', function () { appmenu.open = false; });
    });
  }

  /* The hero window can be dragged around the desktop by its title bar (mouse only).
     Double-click the title bar to send it back. Purely for fun; nothing depends on it. */
  var win = document.querySelector('.hero__window');
  if (win && window.PointerEvent) {
    var desktop = win.closest('.desktop');
    var dx = 0, dy = 0, start = null, home = null;
    var inTitleBar = function (e) {
      var r = win.getBoundingClientRect();
      return e.clientY - r.top < r.height * (52 / 471); // toolbar height in the screenshot
    };
    var place = function () { win.style.transform = (dx || dy) ? 'translate(' + dx + 'px,' + dy + 'px)' : ''; };
    win.addEventListener('pointerdown', function (e) {
      if (e.pointerType !== 'mouse' || e.button !== 0 || !inTitleBar(e)) return;
      e.preventDefault();
      var r = win.getBoundingClientRect(), d = desktop.getBoundingClientRect();
      home = { left: r.left - dx - d.left, top: r.top - dy - d.top, w: r.width, h: r.height, dw: d.width, dh: d.height };
      start = { x: e.clientX - dx, y: e.clientY - dy };
      win.classList.remove('is-returning');
      win.classList.add('is-dragging', 'is-moved');
      try { win.setPointerCapture(e.pointerId); } catch (err) { /* synthetic events */ }
    });
    win.addEventListener('pointermove', function (e) {
      if (!start) return;
      // keep the title bar reachable: below the menu bar, inside the desktop
      dx = Math.max(-home.left - home.w + 120, Math.min(home.dw - home.left - 120, e.clientX - start.x));
      dy = Math.max(30 - home.top, Math.min(home.dh - home.top - 60, e.clientY - start.y));
      place();
    });
    var stop = function () { start = null; win.classList.remove('is-dragging'); };
    win.addEventListener('pointerup', stop);
    win.addEventListener('pointercancel', stop);
    win.addEventListener('dblclick', function (e) {
      if (!inTitleBar(e)) return;
      win.classList.add('is-returning');
      dx = 0; dy = 0;
      place();
    });
  }

  /* Swap a <picture>'s light/dark sources -------------------------------- */
  function show(img, source, data) {
    var width = 668; // screenshots are @2x, 1336px wide
    if (source) source.setAttribute('srcset', data.dark || data.src);
    img.src = data.src;
    img.width = width;
    img.height = Math.round(width * Number(data.h) / Number(data.w));
    img.alt = data.alt;
    img.classList.remove('is-swapping');
    void img.offsetWidth; // restart the animation
    img.classList.add('is-swapping');
  }

  /* Pane tour (tabs) ----------------------------------------------------- */
  var tablist = document.querySelector('.tour__tabs');
  if (tablist) {
    var tabs = Array.prototype.slice.call(tablist.querySelectorAll('[role="tab"]'));
    var panel = document.getElementById('tour-panel');
    var img = panel.querySelector('.tour__img');
    var source = panel.querySelector('.tour__source');
    var paneName = panel.querySelector('.tour__pane');
    var paneText = panel.querySelector('.tour__text');

    // Warm the cache so switching panes doesn't flash.
    var warm = function () {
      tabs.forEach(function (t) { new Image().src = t.dataset.src; });
    };
    if ('requestIdleCallback' in window) requestIdleCallback(warm); else setTimeout(warm, 1500);

    var select = function (tab, focus) {
      tabs.forEach(function (t) {
        var on = t === tab;
        t.setAttribute('aria-selected', on ? 'true' : 'false');
        t.tabIndex = on ? 0 : -1;
      });
      panel.setAttribute('aria-labelledby', tab.id);
      paneName.textContent = tab.querySelector('span').textContent;
      paneText.textContent = tab.dataset.caption;
      show(img, source, tab.dataset);
      if (focus) tab.focus();
    };

    tabs.forEach(function (tab, i) {
      tab.addEventListener('click', function () { select(tab, false); });
      tab.addEventListener('keydown', function (e) {
        var next = null;
        if (e.key === 'ArrowRight' || e.key === 'ArrowDown') next = tabs[(i + 1) % tabs.length];
        else if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') next = tabs[(i - 1 + tabs.length) % tabs.length];
        else if (e.key === 'Home') next = tabs[0];
        else if (e.key === 'End') next = tabs[tabs.length - 1];
        if (next) {
          e.preventDefault();
          select(next, true);
        }
      });
    });
  }

  /* Search examples (toggle buttons) ------------------------------------- */
  var queries = Array.prototype.slice.call(document.querySelectorAll('.query'));
  if (queries.length) {
    var figure = document.getElementById('search-shot');
    var sImg = figure.querySelector('.search__img');
    var sSource = figure.querySelector('.search__source');
    var sCaption = figure.querySelector('.search__caption');
    queries.forEach(function (q) {
      new Image().src = q.dataset.src;
      q.addEventListener('click', function () {
        queries.forEach(function (o) { o.setAttribute('aria-pressed', o === q ? 'true' : 'false'); });
        sCaption.textContent = q.dataset.caption;
        show(sImg, sSource, q.dataset);
      });
    });
  }

  /* Download page: start the download after three seconds ----------------- */
  var pending = document.querySelector('[data-download]');
  if (pending) {
    setTimeout(function () {
      window.location.href = pending.dataset.download;  // the file downloads; the page stays
      pending.textContent = pending.dataset.started;
    }, 3000);
  }
})();
