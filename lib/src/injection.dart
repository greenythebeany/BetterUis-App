import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Mirrors the extension's manifest.json content_scripts: the same files, in
/// the same order, on the same paths. The files are copied from the extension
/// repo into assets/ext/ by tool/sync_extension.sh.
const _ext = 'assets/ext';
const _origin = 'https://is.stuba.sk';

const _mainCss = ['style.css', 'themes.css', 'nothing.css'];
const _mainJs = [
  'layout.js',
  'dom.js',
  'content.js',
  'loader.js',
  'icons.js',
  'mobile.js',
  'i18n.js',
  'header.js',
  'motion.js',
  'sizes.js',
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
];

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

Future<UnmodifiableListView<UserScript>> buildUserScripts() async {
  final scripts = <UserScript>[];

  final shim = await rootBundle.loadString('assets/js/chrome_shim.js');
  final assets = jsonEncode(await _assetUrls());
  scripts.add(_script('chrome_shim.js', 'window.__betterUisAssets = $assets;\n$shim'));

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

  for (final (paths, files) in _idle) {
    for (final f in files) {
      scripts.add(_script(f, _idleWrapper(paths, await _text(f))));
    }
  }

  return UnmodifiableListView(scripts);
}

Future<String> extensionVersion() async {
  try {
    return (await _text('VERSION')).trim();
  } catch (_) {
    return '?';
  }
}
