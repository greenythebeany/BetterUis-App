// App only: the extension's toolbar popup (theme, style, colours, language)
// has no toolbar to live in, so a settings button sits at the right end of
// the logo row and opens the same popup in a sheet over the page.
// window.__betterUisPopup (set by the app) is popup.html with its CSS and
// scripts inlined; it runs in a same-origin srcdoc frame and uses this page's
// chrome shim, so a change applies to the page at once.
(function () {
  'use strict';
  if (window.top !== window || !window.__betterUisPopup) return;

  var GEAR =
    '<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" ' +
    'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0"/>' +
    '<circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/></svg>';

  var CSS =
    '#header > .left > .ba-app-settings{order:1;margin-left:auto;flex:none;width:40px;height:40px;display:grid;place-items:center;' +
    'border:1px solid var(--line,rgba(0,0,0,.12));border-radius:var(--radius-sm,10px);background:var(--surface,#fff);' +
    'color:var(--ink,#1b1b1f);padding:0;cursor:pointer;-webkit-tap-highlight-color:transparent}' +
    '#header > .left > .ba-app-settings:active{transform:scale(.94)}' +
    '#header > .left > .ba-app-settings.has-icon{border:0;background:none;width:40px;height:40px}' +
    '#header > .left > .ba-app-settings.has-icon img{width:36px;height:36px;border-radius:10px;display:block;' +
    'box-shadow:0 1px 3px rgba(0,0,0,.18)}' +
    '#ba-pbar .ba-app-settings.has-icon img{width:30px;height:30px;border-radius:8px;display:block;' +
    'box-shadow:0 1px 3px rgba(0,0,0,.18)}' +
    '.ba-app-sheet{position:fixed;inset:0;z-index:2147483000;display:flex;align-items:flex-end;justify-content:center;' +
    'background:rgba(0,0,0,.45);opacity:0;transition:opacity .18s}' +
    '.ba-app-sheet.is-open{opacity:1}' +
    '.ba-app-sheet-panel{position:relative;display:flex;flex-direction:column;width:100%;max-width:480px;height:min(86vh,760px);background:#14151a;' +
    'border-radius:18px 18px 0 0;overflow:hidden;transform:translateY(24px);transition:transform .18s}' +
    '.ba-app-sheet.is-open .ba-app-sheet-panel{transform:none}' +
    '.ba-app-sheet iframe{display:block;flex:1;width:100%;min-height:0;border:0;background:transparent}' +
    '.ba-app-sheet-bar{flex:none;display:flex;justify-content:flex-end;padding:10px 12px 0}' +
    '.ba-app-sheet-close{width:34px;height:34px;border-radius:50%;border:0;background:rgba(127,127,127,.18);' +
    'color:inherit;font:20px/1 sans-serif;cursor:pointer}';

  // the popup is laid out for a 300px toolbar bubble: let it fill the sheet
  var FRAME_CSS = 'body{width:auto!important;padding-bottom:32px!important}';

  var sheet = null;

  function close() {
    if (!sheet) return;
    var s = sheet;
    sheet = null;
    s.classList.remove('is-open');
    setTimeout(function () { s.remove(); }, 200);
    document.documentElement.style.overflow = '';
  }

  // what the popup calls on chrome.tabs / chrome.runtime, mapped onto this page
  function bridge(frame) {
    var w = frame.contentWindow;
    var page = window.chrome;
    w.close = close;
    w.chrome = {
      storage: page.storage,
      i18n: page.i18n,
      runtime: {
        id: page.runtime.id,
        getURL: function () { return ''; },
        getManifest: function () { return { version: window.__betterUisVersion || '' }; },
        reload: function () { throw new Error('no extension to reload'); },
        sendMessage: function () { return Promise.resolve(); },
        onMessage: page.runtime.onMessage
      },
      tabs: {
        query: function (_, cb) { cb([{ id: 1, url: location.href }]); },
        sendMessage: function (_, message) { if (window.__betterUisDispatch) window.__betterUisDispatch(message); },
        create: function (opts) { if (opts && opts.url) location.href = opts.url; },
        reload: function () { close(); location.reload(); }
      }
    };
  }

  function open() {
    if (sheet) return;
    sheet = document.createElement('div');
    sheet.className = 'ba-app-sheet';
    var panel = document.createElement('div');
    panel.className = 'ba-app-sheet-panel';
    var x = document.createElement('button');
    x.type = 'button';
    x.className = 'ba-app-sheet-close';
    x.setAttribute('aria-label', 'Zavrieť');
    x.textContent = '×';
    x.addEventListener('click', close);
    var frame = document.createElement('iframe');
    frame.title = 'BetterUis';
    var bar = document.createElement('div');
    bar.className = 'ba-app-sheet-bar';
    bar.append(x);
    panel.append(bar, frame);
    sheet.append(panel);
    sheet.addEventListener('click', function (e) { if (e.target === sheet) close(); });
    document.body.append(sheet);
    // the bridge must exist before the popup's own scripts run
    var doc = frame.contentDocument;
    bridge(frame);
    doc.open();
    bridge(frame);
    doc.write(window.__betterUisPopup);
    doc.close();
    var fit = doc.createElement('style');
    fit.textContent = FRAME_CSS;
    doc.head.append(fit);
    // sheet and close button take the popup's own colours (dark or light)
    var paint = function () {
      if (!doc.body) return;
      var cs = frame.contentWindow.getComputedStyle(doc.body);
      panel.style.background = cs.backgroundColor;
      panel.style.color = cs.color;
    };
    paint();
    new MutationObserver(function () { paint(); setTimeout(paint, 300); })
      .observe(doc.body, { attributes: true, attributeFilter: ['class'] });
    document.documentElement.style.overflow = 'hidden';
    requestAnimationFrame(function () { if (sheet) sheet.classList.add('is-open'); });
  }

  function makeButton(extra) {
    var button = document.createElement('button');
    button.type = 'button';
    button.className = 'ba-app-settings' + (extra ? ' ' + extra : '');
    button.setAttribute('aria-label', 'BetterUis');
    if (window.__betterUisIcon) {
      var img = document.createElement('img');
      img.src = window.__betterUisIcon;
      img.alt = '';
      button.classList.add('has-icon');
      button.append(img);
    } else {
      button.innerHTML = GEAR;
    }
    button.addEventListener('click', function (e) { e.preventDefault(); open(); });
    return button;
  }

  // Desktop header (#header > .left) and the phone bar (#ba-pbar, phone.js),
  // which replaces the header on a phone and is built later.
  function addButtons() {
    var left = document.querySelector('#header > .left');
    if (left && !left.querySelector('.ba-app-settings')) left.append(makeButton());
    var bar = document.getElementById('ba-pbar');
    if (bar && !bar.querySelector('.ba-app-settings')) {
      var before = bar.querySelector('.ba-pbar-search, .ba-pbar-menu');
      bar.insertBefore(makeButton('ba-pbar-btn'), before);
    }
    return !!(bar && bar.querySelector('.ba-app-settings'));
  }

  function start() {
    var style = document.createElement('style');
    style.textContent = CSS;
    document.head.append(style);
    // the phone bar is rebuilt on some pages - keep watching for a while
    addButtons();
    var observer = new MutationObserver(addButtons);
    observer.observe(document.body, { childList: true, subtree: true });
    setTimeout(function () { observer.disconnect(); }, 8000);
  }

  window.addEventListener('keydown', function (e) { if (e.key === 'Escape') close(); });
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
})();
