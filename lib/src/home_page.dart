import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart' show kAccent;
import 'about_page.dart';
import 'injection.dart';

const kChromeUserAgent =
    'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

const kHome = 'https://is.stuba.sk/?lang=sk';
const kHost = 'is.stuba.sk';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final Future<UnmodifiableListView<UserScript>> _scripts = buildUserScripts();
  InAppWebViewController? _web;
  late final PullToRefreshController _refresh = PullToRefreshController(
    settings: PullToRefreshSettings(color: kAccent),
    onRefresh: () => _web?.reload(),
  );
  double _progress = 0;
  // status / navigation bar strips take the page's own background
  Color _bar = const Color(0xFFF7F6F7);

  Future<void> _matchBars(InAppWebViewController c) async {
    final css = await c.evaluateJavascript(
        source: 'getComputedStyle(document.body).backgroundColor');
    final m = RegExp(r'rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?')
        .firstMatch('$css');
    if (m == null || m.group(4) == '0') return;
    final color = Color.fromARGB(
        255, int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
    if (!mounted || color == _bar) return;
    final dark = color.computeLuminance() < 0.4;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    ));
    setState(() => _bar = color);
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
        _web?.loadUrl(urlRequest: URLRequest(url: WebUri(kHome)));
      case 'reload':
        _web?.reload();
      case 'about':
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => AboutPage(onDataCleared: () {
            _web?.loadUrl(urlRequest: URLRequest(url: WebUri(kHome)));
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
        backgroundColor: _bar,
        body: _page(FutureBuilder<UnmodifiableListView<UserScript>>(
          future: _scripts,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Chyba pri načítaní štýlov: ${snap.error}'));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator(color: kAccent));
            }
            return InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(kHome)),
              initialUserScripts: snap.data,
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
              onWebViewCreated: (c) => _web = c,
              shouldOverrideUrlLoading: _route,
              onProgressChanged: (_, p) {
                setState(() => _progress = p / 100);
                if (p == 100) _refresh.endRefreshing();
              },
              onLoadStop: (c, __) {
                _refresh.endRefreshing();
                _matchBars(c);
              },
              onReceivedError: (_, req, __) {
                if (req.isForMainFrame ?? true) _refresh.endRefreshing();
              },
            );
          },
        )),
      ),
    );
  }

  // No app bar: the page runs up to a strip in the page's own background colour behind the status
  // bar (wifi, battery, camera), with the load progress as a thin line on
  // the page's top edge. Long-press the strip for the menu.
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
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: web),
              if (_progress < 1)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 2,
                    color: kAccent,
                    backgroundColor: Colors.transparent,
                  ),
                ),
            ],
          ),
        ),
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
