import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mirrors the extension's manifest.json content_scripts: the same files, in
/// the same order, on the same paths. The files are copied from the extension
/// repo into assets/ext/ by tool/sync_extension.sh.
const _ext = 'assets/ext';
const _origin = 'https://is.stuba.sk';

const _mainCss = ['style.css', 'themes.css', 'nothing.css'];
const _mainJs = [
  'hosts.js',
  'logos.js',
  'layout.js',
  'dom.js',
  'content.js',
  'loader.js',
  'avatars.js',
  'icons.js',
  'mobile.js',
  'i18n.js',
  'header.js',
  'phone.js',
  'motion.js',
  'season.js',
  'sizes.js',
  'emails.js',
];

/// manifest: *://is.stuba.sk/auth/*, *://is.stuba.sk/system/login.pl*
const _loginPaths = r'^\/auth\/|^\/system\/login\.pl';

/// document_idle entries.
const _idle = <(String, List<String>)>[
  (
    r'^\/auth\/student\/pruchod_studiem\.pl|^\/auth\/studijni\/studijni_povinnosti\.pl',
    ['studies.js'],
  ),
  (r'^\/auth\/katalog\/rozvrhy_view\.pl', ['i18n.js', 'timetable.js']),
  (r'^\/(auth\/)?lide\/', ['people.js']),
  (r'^\/auth\/dok_server\/dokumenty_cteni\.pl', ['documents.js']),
];

/// popup.html with its stylesheet and scripts inlined, for the app's settings
/// sheet (assets/js/app_settings.js). update.js is left out: the app is
/// updated from its own releases, not the extension's.
Future<String> _popupDocument() async {
  var html = await _text('popup.html');
  html = html.replaceAll(RegExp(r'<link[^>]*>\s*'), '');
  final themes = await _text('themes.css');
  final at = html.indexOf('<style>');
  if (at >= 0) html = html.replaceRange(at, at + 7, '<style>\n$themes\n');
  for (final f in ['hosts.js', 'dom.js', 'i18n.js', 'popup.js']) {
    final js = (await _text(f)).replaceAll('</script', r'<\/script');
    final tag = '<script src="$f"></script>';
    final i = html.indexOf(tag);
    if (i >= 0) html = html.replaceRange(i, i + tag.length, '<script>\n$js\n</script>');
  }
  return html.replaceAll(RegExp(r'<script src="[^"]*"></script>\s*'), '');
}

/// The app keeps the page clear of the status and navigation bars itself
/// (home_page.dart _page). mobile.js would add viewport-fit=cover, and newer
/// Android WebViews then report the bars as safe-area insets too, so the
/// page's header got the status bar's height twice. Add the viewport first,
/// without viewport-fit=cover (mobile.js keeps an existing one).
const _viewport = r'''
(function () {
  function add() {
    if (document.querySelector('meta[name="viewport"]')) return;
    var meta = document.createElement('meta');
    meta.name = 'viewport';
    meta.content = 'width=device-width, initial-scale=1';
    document.head.prepend(meta);
  }
  // and in case the WebView still reports the bars as safe-area insets:
  // the phone bar, menu and skeleton never add the status bar's height here
  var css = document.createElement('style');
  css.textContent =
    'html #ba-pbar{height:54px!important;padding-top:0!important}' +
    'html .ba-drawer-top{padding-top:0!important}' +
    'html #ba-skel.ba-skel-out,html:is(.ba-leaving,.ba-leaving-back,.ba-arrive-wait) #ba-skel{top:54px!important}' +
    'html #betterais-mbar{padding-top:0!important}';
  (document.head || document.documentElement).append(css);
  if (document.head) return add();
  var watch = new MutationObserver(function () {
    if (!document.head) return;
    watch.disconnect();
    add();
  });
  watch.observe(document.documentElement || document, { childList: true, subtree: true });
})();
''';

UserScript _script(String name, String source) => UserScript(
      groupName: 'betteruis',
      source: '// betteruis: $name\n$source',
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      forMainFrameOnly: true,
      allowedOriginRules: {_origin},
    );

/// Appends CSS to <html> at document start, before the page's own sheets
/// (same cascade position as extension content-script CSS).
String _cssInjector(List<String> sheets, {String? pathRegex}) {
  final css = jsonEncode(sheets);
  final guard = pathRegex == null ? '' : 'if (!/$pathRegex/.test(location.pathname)) return;';
  return '''
(function () {
  $guard
  var sheets = $css;
  function add() {
    var root = document.documentElement;
    sheets.forEach(function (css) {
      var s = document.createElement('style');
      s.setAttribute('data-betteruis', '');
      s.textContent = css;
      root.appendChild(s);
    });
  }
  if (document.documentElement) { add(); return; }
  new MutationObserver(function (_, o) {
    if (document.documentElement) { o.disconnect(); add(); }
  }).observe(document, { childList: true });
})();''';
}

String _idleWrapper(String pathRegex, String source) => '''
(function () {
  if (!/$pathRegex/.test(location.pathname)) return;
  function run() {
$source
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', run, { once: true });
  } else {
    run();
  }
})();''';

Future<String> _text(String file) => rootBundle.loadString('$_ext/$file', cache: false);

/// chrome.runtime.getURL targets (the Nothing style's fonts) as data: URLs.
Future<Map<String, String>> _assetUrls() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  final out = <String, String>{};
  for (final path in manifest.listAssets()) {
    if (!path.startsWith('$_ext/fonts/') || !path.endsWith('.woff2')) continue;
    final bytes = await rootBundle.load(path);
    out[path.substring(_ext.length + 1)] =
        'data:font/woff2;base64,${base64Encode(bytes.buffer.asUint8List())}';
  }
  return out;
}

/// Login page: "Toto je bezpečné zariadenie (30 dní)" ticked by default, so
/// the app stays signed in for 30 days instead of until UIS drops the
/// session cookie. Still a visible checkbox the user can untick.
const _rememberLogin = r'''
(function () {
  if (!/^\/system\/login\.pl/.test(location.pathname)) return;
  function tick() {
    var box = document.getElementById('credential_cookie');
    if (box && !box.hasAttribute('data-betteruis-ticked')) {
      box.setAttribute('data-betteruis-ticked', '');
      box.checked = true;
    }
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', tick);
  else tick();
})();
''';

/// UIS's cookie bar, answered with the app's own question (cookie_sheet.dart):
/// "CookieAllowed" or "CookieDisallowed" - declined, the bar wipes the page's
/// localStorage on every page. Never shown.
String _cookieBar(bool allowed) {
  final value = allowed ? 'CookieAllowed' : 'CookieDisallowed';
  return '''
(function () {
  if (!/(^|; )cookiebar=$value(;|\$)/.test(document.cookie)) {
    document.cookie = 'cookiebar=$value; max-age=31536000; path=/; SameSite=Lax; Secure';
  }
  var s = document.createElement('style');
  s.textContent = '#cookie-bar { display: none !important; }';
  document.documentElement.appendChild(s);
})();
''';
}

/// JavaScript handler (home_page.dart) that recolours the status and
/// navigation bar strips and the loading indicators: (body background,
/// accent), both computed CSS colours.
const kBarHandler = 'betteruisBar';

/// JavaScript handler (home_page.dart) that keeps the extension settings
/// (chrome_shim.js storage, one JSON string) in SharedPreferences.
const kStoreHandler = 'betteruisStore';

/// The WebView writes localStorage to disk late, so a change made shortly
/// before the app is closed was lost (the theme came back light). The shim
/// mirrors every write here; the next launch hands it back as
/// window.__betterUisSeed.
const _storeKey = 'extensionStorage';

Future<String?> _storedSettings() async {
  try {
    return (await SharedPreferences.getInstance()).getString(_storeKey);
  } catch (_) {
    return null;
  }
}

Future<void> storeSettings(String json) async =>
    (await SharedPreferences.getInstance()).setString(_storeKey, json);

Future<void> clearStoredSettings() async =>
    (await SharedPreferences.getInstance()).remove(_storeKey);

/// Theme, style or colour changes (settings sheet, system dark mode) restyle
/// the page without a load, so onLoadStop never sees them: report the body
/// background and the accent whenever <html> or <body> attributes change,
/// and again after the theme's transition has settled.
/// window.__betterUisBars() reports again unconditionally (onLoadStop).
const _barWatch = r'''
(function () {
  var last = '';
  var ctx = null;
  // --link is a color-mix(), computed as "color(srgb ...)": paint it on a
  // 1x1 canvas and read back plain "rgb(r, g, b)" for the app
  function rgb(css) {
    if (!ctx) {
      var canvas = document.createElement('canvas');
      canvas.width = canvas.height = 1;
      ctx = canvas.getContext('2d', { willReadFrequently: true });
    }
    if (/^rgba?\([^)]*,\s*0\)$/.test(css) || css === 'transparent') return css;
    ctx.clearRect(0, 0, 1, 1);
    ctx.fillStyle = '#000';
    ctx.fillStyle = css;
    ctx.fillRect(0, 0, 1, 1);
    var d = ctx.getImageData(0, 0, 1, 1).data;
    return 'rgb(' + d[0] + ', ' + d[1] + ', ' + d[2] + ')';
  }
  function accent() {
    var probe = document.createElement('betteruis-probe');
    probe.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden;color:var(--link)';
    document.body.appendChild(probe);
    var c = getComputedStyle(probe).color;
    probe.remove();
    return rgb(c);
  }
  function send() {
    var bridge = window.flutter_inappwebview;
    if (!document.body || !bridge || !bridge.callHandler) return;
    var bg = rgb(getComputedStyle(document.body).backgroundColor);
    var link = accent();
    if (bg + link === last) return;
    last = bg + link;
    bridge.callHandler('betteruisBar', bg, link);
  }
  window.__betterUisBars = function () { last = ''; send(); };
  function soon() {
    send();
    requestAnimationFrame(send);
    setTimeout(send, 250);
    setTimeout(send, 700);
  }
  function watch() {
    var mo = new MutationObserver(soon);
    var opts = { attributes: true, attributeFilter: ['class', 'style', 'data-theme', 'data-style'] };
    mo.observe(document.documentElement, opts);
    mo.observe(document.body, opts);
    document.addEventListener('transitionend', function (e) {
      if (e.target === document.body || e.target === document.documentElement) send();
    }, true);
    send();
  }
  window.addEventListener('flutterInAppWebViewPlatformReady', send);
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watch);
  else watch();
})();
''';

Future<UnmodifiableListView<UserScript>> buildUserScripts({required bool cookiesAllowed}) async {
  final scripts = <UserScript>[];

  final shim = await rootBundle.loadString('assets/js/chrome_shim.js');
  final assets = jsonEncode(await _assetUrls());
  final seed = jsonEncode(await _storedSettings());
  scripts.add(_script('chrome_shim.js',
      'window.__betterUisAssets = $assets;\nwindow.__betterUisSeed = $seed;\n$shim'));

  // UIS cookie bar: the answer from the app's own question, never shown
  scripts.add(_script('cookie bar', _cookieBar(cookiesAllowed)));
  scripts.add(_script('remember login', _rememberLogin));
  scripts.add(_script('bar colour', _barWatch));
  scripts.add(_script('viewport', _viewport));

  scripts.add(_script(
    'main css',
    _cssInjector([for (final f in _mainCss) await _text(f)]),
  ));
  scripts.add(_script(
    'login.css',
    _cssInjector([await _text('login.css')], pathRegex: _loginPaths),
  ));

  for (final f in _mainJs) {
    scripts.add(_script(f, await _text(f)));
  }

  final popup = jsonEncode(await _popupDocument());
  final version = jsonEncode(await extensionVersion());
  final settings = await rootBundle.loadString('assets/js/app_settings.js');
  final icon = jsonEncode(await _iconUrl());
  scripts.add(_script('app_settings.js',
      'window.__betterUisPopup = $popup;\nwindow.__betterUisVersion = $version;\n'
      'window.__betterUisIcon = $icon;\n$settings'));

  for (final (paths, files) in _idle) {
    for (final f in files) {
      scripts.add(_script(f, _idleWrapper(paths, await _text(f))));
    }
  }

  return UnmodifiableListView(scripts);
}

/// The extension's toolbar icon (icons/icon128.png) as a data: URL, for the
/// settings button in the page header.
Future<String?> _iconUrl() async {
  try {
    final bytes = await rootBundle.load('$_ext/icon128.png');
    return 'data:image/png;base64,${base64Encode(bytes.buffer.asUint8List())}';
  } catch (_) {
    return null;
  }
}

Future<String> extensionVersion() async {
  try {
    return (await _text('VERSION')).trim();
  } catch (_) {
    return '?';
  }
}
