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
        backgroundColor: Colors.white,
        appBar: AppBar(
          toolbarHeight: 44,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          titleSpacing: 16,
          title: const Text('BetterUis',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          actions: [
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'home', child: Text('Domov')),
                PopupMenuItem(value: 'reload', child: Text('Obnoviť')),
                PopupMenuItem(value: 'about', child: Text('O aplikácii')),
              ],
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: _progress < 1
                ? LinearProgressIndicator(value: _progress, minHeight: 2, color: kAccent)
                : const SizedBox(height: 2),
          ),
        ),
        body: FutureBuilder<UnmodifiableListView<UserScript>>(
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
              onLoadStop: (_, __) => _refresh.endRefreshing(),
              onReceivedError: (_, req, __) {
                if (req.isForMainFrame ?? true) _refresh.endRefreshing();
              },
            );
          },
        ),
      ),
    );
  }
}
