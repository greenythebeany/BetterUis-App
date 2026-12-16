import 'dart:collection';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart' show kAccent, kBrand;
import 'about_page.dart';
import 'loading_screen.dart';
import 'cookie_sheet.dart';
import 'injection.dart';
import 'notifier.dart';
import 'update_sheet.dart';
import 'updater.dart';

/// The app opens on the personal administration (/auth/); signed out, UIS
/// shows its login form there. Language: the last one used in UIS (lang= in
/// the address), kept in SharedPreferences - not a cookie: UIS's cookie bar
/// deletes every script-visible cookie once cookies are declined.
const kLangPref = 'lang';
const kLangs = {'sk', 'cz', 'en'};
String homeUrl(String lang) => 'https://$kHost/auth/?lang=$lang';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final Future<UnmodifiableListView<UserScript>> _scripts =
      _cookieConsent().then((allowed) => buildUserScripts(cookiesAllowed: allowed));
  late final Future<String> _start = _savedLang().then((l) => homeUrl(_lang = l));
  String _lang = 'sk';
  late final Future<(UnmodifiableListView<UserScript>, String)> _ready =
      Future.wait<Object>([_scripts, _start]).then(
          (r) => (r[0] as UnmodifiableListView<UserScript>, r[1] as String));

  static Future<String> _savedLang() async {
    try {
      final v = (await SharedPreferences.getInstance()).getString(kLangPref);
      if (v != null && kLangs.contains(v)) return v;
    } catch (_) {}
    return 'sk';
  }

  /// UIS asks about cookies: once, in the BetterUis look (cookie_sheet.dart),
  /// before the first page loads; the answer is kept.
  static const _cookiePref = 'cookies';

  Future<bool> _cookieConsent() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_cookiePref);
      if (saved != null) return saved == 'all';
    } catch (_) {}
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return false;
    final allowed = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          isDismissible: false,
          enableDrag: false,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: .45),
          builder: (_) => CookieSheet(accent: _accent, dark: _bar.computeLuminance() < 0.4),
        ) ??
        false;
    try {
      await prefs?.setString(_cookiePref, allowed ? 'all' : 'essential');
    } catch (_) {}
    return allowed;
  }

  void _rememberLang(WebUri? url) {
    // UIS separates parameters with ";" as well as "&"
    if (url == null || url.host != kHost) return;
    final lang = RegExp(r'[?;&]lang=([a-z]+)').firstMatch(url.toString())?.group(1);
    if (lang == null || !kLangs.contains(lang) || lang == _lang) return;
    _lang = lang;
    SharedPreferences.getInstance()
        .then((prefs) => prefs.setString(kLangPref, lang))
        .catchError((_) => false);
  }

  InAppWebViewController? _web;
  late final PullToRefreshController _refresh = PullToRefreshController(
    settings: PullToRefreshSettings(color: kAccent),
    onRefresh: () => _web?.reload(),
  );
  // status / navigation bar strips take the page's own background, the
  // loading line and the pull-to-refresh spinner its accent; both kept for
  // the next launch so the first load already has them
  Color _bar = const Color(0xFFF7F6F7);
  Color _accent = kAccent;
  static const _barPref = 'barColor';
  static const _accentPref = 'accentColor';

  /// A notification's page, when it arrives before the WebView is ready.
  String? _pending;

  /// Notification tap: UIS pages open here, anything else (the update's
  /// release page) outside the app.
  void _openPayload(String payload) {
    final uri = Uri.tryParse(payload.startsWith('/') ? 'https://$kHost$payload' : payload);
    if (uri == null) return;
    if (!_isUis(uri)) {
      launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    final web = _web;
    if (web == null) {
      _pending = uri.toString();
    } else {
      web.loadUrl(urlRequest: URLRequest(url: WebUri(uri.toString())));
    }
  }

  Future<void> _startNotifier() async {
    // iOS runs no 30-minute background checks for an app like this one;
    // notifications are Android only for now
    if (Platform.isIOS) return;
    try {
      final launched = await initNotifier(_openPayload);
      if (launched != null) _openPayload(launched);
      final prefs = await SharedPreferences.getInstance();
      // asked once, on the first launch with notifications; turned off or
      // on later in "O aplikácii"
      if (!(prefs.getBool('notify.asked') ?? false)) {
        await prefs.setBool('notify.asked', true);
        await requestNotificationPermission();
      }
    } catch (_) {}
  }

  Future<void> _offerUpdate() async {
    // updates come as an APK from GitHub: Android only
    if (Platform.isIOS) return;
    final r = await updateForBanner();
    if (r == null || !mounted) return;
    final open = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .45),
      builder: (_) => UpdateSheet(
        release: r,
        accent: _accent,
        dark: _bar.computeLuminance() < 0.4,
      ),
    );
    if (open == true) {
      launchUrl(Uri.parse(r.url), mode: LaunchMode.externalApplication);
    } else if (open == false) {
      // "Neskôr": not again for this version; swiped away, it comes back
      // on the next start
      dismissUpdate(r.version);
    }
  }

  @override
  void initState() {
    super.initState();
    _startNotifier();
    Future.delayed(const Duration(seconds: 3), _offerUpdate);
    // a slow or unreachable UIS must not leave the loading screen up for good
    Future.delayed(const Duration(seconds: 20), _pageShown);
    SharedPreferences.getInstance().then((prefs) {
      final bar = prefs.getInt(_barPref);
      final accent = prefs.getInt(_accentPref);
      if (!mounted) return;
      if (bar != null) _setBar(Color(bar));
      if (accent != null) _setAccent(Color(accent));
    }).catchError((_) {});
  }

  /// A computed CSS colour, "rgb(r, g, b)" or "rgba(r, g, b, a)"; null when
  /// missing or fully transparent.
  static Color? _cssColor(Object? css) {
    final m = RegExp(r'rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?')
        .firstMatch('$css');
    if (m == null || m.group(4) == '0') return null;
    return Color.fromARGB(
        255, int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  }

  /// From the page (injection.dart, _barWatch): on every load and whenever
  /// the theme, style or accent changes without one.
  void _onPageColors(List<dynamic> args) {
    final bar = _cssColor(args.isNotEmpty ? args[0] : null);
    final accent = _cssColor(args.length > 1 ? args[1] : null);
    SharedPreferences.getInstance().then((prefs) {
      if (bar != null) prefs.setInt(_barPref, bar.toARGB32());
      if (accent != null) prefs.setInt(_accentPref, accent.toARGB32());
    }).catchError((_) {});
    if (bar != null) _setBar(bar);
    if (accent != null) _setAccent(accent);
  }

  /// Until the first page has painted, a loading screen covers the WebView
  /// (black until then) and the bar strips (loading_screen.dart).
  bool _loaded = false;

  void _pageShown() {
    if (_loaded || !mounted) return;
    // one more frame, so the page is on screen under the fade
    Future.delayed(const Duration(milliseconds: 180), () {
      if (_loaded || !mounted) return;
      setState(() => _loaded = true);
      _barStyle(_bar);
    });
  }

  void _setBar(Color color) {
    if (!mounted || color == _bar) return;
    if (_loaded) _barStyle(color);
    setState(() => _bar = color);
  }

  void _barStyle(Color color) {
    final dark = color.computeLuminance() < 0.4;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    ));
  }

  void _setAccent(Color color) {
    if (!mounted || color == _accent) return;
    _refresh.setColor(color);
    setState(() => _accent = color);
  }

  static const _downloads = MethodChannel('betteruis/download');

  /// Content-Disposition's filename (RFC 5987 filename* first).
  static String _fileName(DownloadStartRequest r) {
    final d = r.contentDisposition ?? '';
    final star = RegExp(r"filename\*\s*=\s*[^']*'[^']*'([^;]+)", caseSensitive: false).firstMatch(d);
    if (star != null) {
      try {
        return Uri.decodeComponent(star.group(1)!.trim());
      } catch (_) {}
    }
    final plain = RegExp(r'filename\s*=\s*"?([^";]+)"?', caseSensitive: false).firstMatch(d);
    return plain?.group(1)?.trim() ?? r.suggestedFilename ?? '';
  }

  /// A file from UIS goes to Downloads via MainActivity.kt with the page's
  /// cookies; anything else opens outside the app.
  Future<void> _download(DownloadStartRequest req) async {
    final url = req.url;
    if (!_isUis(url)) {
      launchUrl(url, mode: LaunchMode.externalApplication);
      return;
    }
    // iOS: no download channel (MainActivity.kt); WKWebView shows PDFs and
    // images itself, with the page's cookies, and offers Share from there
    if (Platform.isIOS) {
      _web?.loadUrl(urlRequest: URLRequest(url: url));
      return;
    }
    String? name;
    try {
      final cookies = await CookieManager.instance().getCookies(url: url);
      name = await _downloads.invokeMethod<String>('enqueue', {
        'url': url.toString(),
        'cookie': cookies.map((c) => '${c.name}=${c.value}').join('; '),
        'userAgent': kChromeUserAgent,
        'disposition': req.contentDisposition ?? '',
        'mimeType': req.mimeType ?? '',
        'name': _fileName(req),
      });
    } catch (_) {}
    if (!mounted) return;
    _toast(
      name == null ? Icons.error_outline_rounded : Icons.download_rounded,
      name == null ? 'Súbor sa nepodarilo stiahnuť' : 'Sťahuje sa',
      name ?? 'Skús to znova',
    );
  }

  /// A short note in the BetterUis look: a card in the page's own colours
  /// (light or dark, from the bar colour) with an accent icon tile.
  void _toast(IconData icon, String title, String detail) {
    final dark = _bar.computeLuminance() < 0.4;
    final surface = dark ? const Color(0xFF1B191A) : Colors.white;
    final ink = dark ? const Color(0xFFF3F1F2) : const Color(0xFF1A1718);
    final mute = dark ? const Color(0xFFA8A1A5) : const Color(0xFF6B6468);
    final line = dark ? const Color(0xFF2E2A2C) : const Color(0xFFE7E2E4);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surface,
        elevation: 6,
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 96),
        padding: const EdgeInsets.all(12),
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: line),
        ),
        content: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Color.alphaBlend(_accent.withValues(alpha: dark ? .22 : .12), surface),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: dark ? Colors.white : _accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: mute, fontSize: 13.5)),
                ],
              ),
            ),
          ],
        ),
      ));
  }

  static bool _isUis(Uri? uri) =>
      uri != null && uri.scheme == 'https' && uri.host == kHost;

  Future<NavigationActionPolicy> _route(
      InAppWebViewController controller, NavigationAction action) async {
    final uri = action.request.url;
    if (uri == null || !action.isForMainFrame) return NavigationActionPolicy.ALLOW;
    if (_isUis(uri)) return NavigationActionPolicy.ALLOW;
    if (uri.scheme == 'about' || uri.scheme == 'data' || uri.scheme == 'blob') {
      return NavigationActionPolicy.ALLOW;
    }
    // http://is.stuba.sk -> force https instead of leaving the app
    if (uri.scheme == 'http' && uri.host == kHost) {
      controller.loadUrl(urlRequest: URLRequest(url: WebUri(uri.replace(scheme: 'https').toString())));
      return NavigationActionPolicy.CANCEL;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    return NavigationActionPolicy.CANCEL;
  }

  Future<void> _back() async {
    final web = _web;
    if (web != null && await web.canGoBack()) {
      await web.goBack();
    } else {
      await SystemNavigator.pop();
    }
  }

  void _menu(String action) {
    switch (action) {
      case 'home':
        _web?.loadUrl(urlRequest: URLRequest(url: WebUri(homeUrl(_lang))));
      case 'reload':
        _web?.reload();
      case 'about':
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => AboutPage(onDataCleared: () {
            _web?.loadUrl(urlRequest: URLRequest(url: WebUri(homeUrl(_lang))));
          }),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: _loaded ? _bar : kBrand,
        body: Stack(children: [
          Positioned.fill(child: _page(FutureBuilder<(UnmodifiableListView<UserScript>, String)>(
          future: _ready,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Chyba pri načítaní štýlov: ${snap.error}'));
            }
            if (!snap.hasData) return const SizedBox.expand();
            return InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(snap.data!.$2)),
              initialUserScripts: snap.data!.$1,
              pullToRefreshController: _refresh,
              initialSettings: InAppWebViewSettings(
                // UIS shows "browser not supported" for the stock WebView
                // user agent ("; wv", "Version/4.0"); present as mobile Chrome
                userAgent: kChromeUserAgent,
                useShouldOverrideUrlLoading: true,
                supportMultipleWindows: false,
                javaScriptCanOpenWindowsAutomatically: false,
                thirdPartyCookiesEnabled: false,
                transparentBackground: false,
                useHybridComposition: true,
              ),
              onWebViewCreated: (c) {
                _web = c;
                c.addJavaScriptHandler(handlerName: kBarHandler, callback: _onPageColors);
                c.addJavaScriptHandler(handlerName: 'betteruisAbout', callback: (_) => _menu('about'));
                c.addJavaScriptHandler(
                  handlerName: kStoreHandler,
                  callback: (args) {
                    if (args.isNotEmpty && args.first is String) storeSettings(args.first as String);
                  },
                );
              },
              shouldOverrideUrlLoading: _route,
              onDownloadStartRequest: (_, req) => _download(req),
              onProgressChanged: (_, p) {
                if (p == 100) _refresh.endRefreshing();
              },
              onPageCommitVisible: (_, __) => _pageShown(),
              onLoadStop: (c, url) {
                final pending = _pending;
                if (pending != null) {
                  _pending = null;
                  c.loadUrl(urlRequest: URLRequest(url: WebUri(pending)));
                }
                _rememberLang(url);
                _refresh.endRefreshing();
                _pageShown();
                c.evaluateJavascript(source: 'window.__betterUisBars && window.__betterUisBars()');
              },
              onReceivedError: (_, req, __) {
                if (req.isForMainFrame ?? true) {
                  _refresh.endRefreshing();
                  _pageShown();
                }
              },
            );
          },
        ))),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: _loaded,
              child: AnimatedOpacity(
                opacity: _loaded ? 0 : 1,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOut,
                child: const LoadingScreen(),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // No app bar: the page runs up to a strip in the page's own background colour behind the status
  // bar (wifi, battery, camera). No load progress line: the page's own
  // swipe and skeleton show it loading. Long-press the strip for the menu.
  Widget _page(Widget web) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPressStart: (d) => _openMenu(d.globalPosition),
          child: SizedBox(height: top, width: double.infinity),
        ),
        Expanded(child: web),
        SizedBox(height: bottom),
      ],
    );
  }

  Future<void> _openMenu(Offset at) async {
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: const [
        PopupMenuItem(value: 'home', child: Text('Domov')),
        PopupMenuItem(value: 'reload', child: Text('Obnoviť')),
        PopupMenuItem(value: 'about', child: Text('O aplikácii')),
      ],
    );
    if (action != null) _menu(action);
  }
}
