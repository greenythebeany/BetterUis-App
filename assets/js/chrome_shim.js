// Minimal stand-in for the extension APIs the BetterUis content scripts call
// (chrome.storage.local, chrome.storage.onChanged, chrome.runtime, chrome.i18n).
// Storage lives in is.stuba.sk's localStorage under one key; nothing leaves
// the device. window.__betterUisAssets (set by the app) maps extension paths
// such as fonts/x.woff2 to data: URLs for chrome.runtime.getURL.
(function () {
  'use strict';
  if (window.__betterUisShim) return;
  window.__betterUisShim = true;

  var KEY = 'betteruis-app:storage';
  var listeners = [];

  // Not localStorage: UIS's cookie bar wipes it on every page once cookies
  // are declined (the app declines them), so settings never survived a
  // click. sessionStorage is left alone and lasts as long as the WebView;
  // the app keeps the copy that outlives it (SharedPreferences, handler
  // betteruisStore) and hands it back at launch as window.__betterUisSeed.
  var store = window.sessionStorage;
  function persist(json) {
    var bridge = window.flutter_inappwebview;
    if (bridge && bridge.callHandler) bridge.callHandler('betteruisStore', json);
    else window.addEventListener('flutterInAppWebViewPlatformReady', function () { persist(json); }, { once: true });
  }
  function raw() {
    try { return store.getItem(KEY); } catch (_) { return null; }
  }
  try {
    if (raw() === null) {
      var seed = window.__betterUisSeed;
      store.setItem(KEY, typeof seed === 'string' ? seed : '{}');
    }
  } catch (_) { /* storage disabled */ }

  function load() {
    try { return JSON.parse(raw()) || {}; } catch (_) { return {}; }
  }
  function save(data) {
    var json = JSON.stringify(data);
    try { store.setItem(KEY, json); } catch (_) { /* quota / disabled */ }
    persist(json);
  }

  // content.js paints at once from its own localStorage cache (betterais:*)
  // and only then reads chrome.storage; the cookie bar wiped that cache too,
  // so every page flashed the default look. Put it back before content.js.
  (function restoreCache() {
    var d = load();
    function put(key, value) {
      if (value === undefined || value === null) return;
      try { localStorage.setItem('betterais:' + key, typeof value === 'string' ? value : JSON.stringify(value)); } catch (_) { /* disabled */ }
    }
    put('theme', d.theme);
    put('linkColor', d.linkColor);
    put('forcedTheme', d.forcedTheme);
    put('uiStyle', d.uiStyle);
    put('schedule', d.schedule);
    if (typeof d.animations === 'boolean') put('animations', String(d.animations));
  })();
  function clone(v) { return v === undefined ? v : JSON.parse(JSON.stringify(v)); }
  function emit(changes) {
    if (!Object.keys(changes).length) return;
    listeners.slice().forEach(function (fn) {
      try { fn(changes, 'local'); } catch (e) { console.error(e); }
    });
  }
  function done(cb, value) {
    if (typeof cb === 'function') { setTimeout(function () { cb(value); }, 0); return undefined; }
    return Promise.resolve(value);
  }

  var local = {
    get: function (keys, cb) {
      if (typeof keys === 'function') { cb = keys; keys = null; }
      var data = load();
      var out = {};
      if (keys == null) {
        out = clone(data);
      } else if (typeof keys === 'string') {
        if (keys in data) out[keys] = clone(data[keys]);
      } else if (Array.isArray(keys)) {
        keys.forEach(function (k) { if (k in data) out[k] = clone(data[k]); });
      } else if (typeof keys === 'object') {
        Object.keys(keys).forEach(function (k) { out[k] = k in data ? clone(data[k]) : keys[k]; });
      }
      return done(cb, out);
    },
    set: function (items, cb) {
      var data = load();
      var changes = {};
      Object.keys(items || {}).forEach(function (k) {
        changes[k] = { oldValue: clone(data[k]), newValue: clone(items[k]) };
        data[k] = clone(items[k]);
      });
      save(data);
      emit(changes);
      return done(cb);
    },
    remove: function (keys, cb) {
      var data = load();
      var changes = {};
      [].concat(keys).forEach(function (k) {
        if (k in data) { changes[k] = { oldValue: data[k] }; delete data[k]; }
      });
      save(data);
      emit(changes);
      return done(cb);
    },
    clear: function (cb) {
      var data = load();
      var changes = {};
      Object.keys(data).forEach(function (k) { changes[k] = { oldValue: data[k] }; });
      save({});
      emit(changes);
      return done(cb);
    }
  };

  var noopEvent = { addListener: function () {}, removeListener: function () {}, hasListener: function () { return false; } };
  var assets = window.__betterUisAssets || {};

  var api = window.chrome || {};
  api.storage = {
    local: local,
    onChanged: {
      addListener: function (fn) { listeners.push(fn); },
      removeListener: function (fn) { listeners = listeners.filter(function (l) { return l !== fn; }); },
      hasListener: function (fn) { return listeners.indexOf(fn) !== -1; }
    }
  };
  api.runtime = api.runtime || {};
  api.runtime.getURL = function (path) { return assets[String(path).replace(/^\//, '')] || ''; };
  // content.js listens here for the popup's chrome.tabs.sendMessage; the
  // app's settings sheet (app_settings.js) delivers through __betterUisDispatch
  var messageListeners = [];
  api.runtime.onMessage = {
    addListener: function (fn) { messageListeners.push(fn); },
    removeListener: function (fn) { messageListeners = messageListeners.filter(function (l) { return l !== fn; }); },
    hasListener: function (fn) { return messageListeners.indexOf(fn) !== -1; }
  };
  window.__betterUisDispatch = function (message) {
    messageListeners.slice().forEach(function (fn) {
      try { fn(message, { id: api.runtime.id }, function () {}); } catch (e) { console.error(e); }
    });
  };
  api.runtime.sendMessage = api.runtime.sendMessage || function () { return Promise.resolve(); };
  api.runtime.id = api.runtime.id || 'betteruis-app';
  api.i18n = api.i18n || {
    getMessage: function () { return ''; },
    getUILanguage: function () { return navigator.language || 'sk'; }
  };
  window.chrome = api;
})();
