import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'src/home_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // edge to edge: the app draws behind the status and navigation bars (white,
  // dark icons) - home_page.dart keeps the page clear of them
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  // Prereleases: the page can be inspected from chrome://inspect over USB
  // debugging, as Chrome's own tabs can - the only way to see what the
  // injected scripts do inside Android's WebView. Off for a store release.
  InAppWebViewController.setWebContentsDebuggingEnabled(true);
  runApp(const BetterUisApp());
}

/// Default BetterUis accent (content.js DEFAULT_LINK).
const kAccent = Color(0xFF7A1030);

class BetterUisApp extends StatelessWidget {
  const BetterUisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BetterUis',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: kAccent, brightness: Brightness.light),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}
