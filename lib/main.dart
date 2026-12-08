import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/home_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // edge to edge: the app draws behind the status and navigation bars -
  // home_page.dart keeps the page clear of them. Light icons first: the
  // loading screen is the brand maroon.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const BetterUisApp());
}

/// Default BetterUis accent (content.js DEFAULT_LINK).
const kAccent = Color(0xFF7A1030);

/// Launcher icon tile, native splash and loading screen background.
const kBrand = Color(0xFF7E112E);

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
