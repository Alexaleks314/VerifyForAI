import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'main_page.dart';
import 'upload_page.dart';

void main() {
  usePathUrlStrategy();
  runApp(const VerifyForAiApp());
}

class VerifyForAiApp extends StatelessWidget {
  const VerifyForAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VerifyForAI',
      theme: ThemeData(
        fontFamily: 'Ubuntu',
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E1729),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF2862F5),
          surface: Color(0xFF111C30),
        ),
        useMaterial3: true,
      ),
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: const TextScaler.linear(1.2),
          ),
          child: child!,
        );
      },
      initialRoute: Uri.base.hasQuery
          ? '${Uri.base.path}?${Uri.base.query}'
          : Uri.base.path,
      onGenerateRoute: (settings) {
        final routeUri = Uri.parse(settings.name ?? '/');
        if (routeUri.path == '/upload') {
          final args = settings.arguments as UploadRouteArguments?;
          final requestedLevel = args?.level ??
              int.tryParse(routeUri.queryParameters['level'] ?? '') ?? 2;
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => UploadPage(
              image: args?.image,
              fileName: args?.fileName,
              isEnglish: args?.isEnglish ?? true,
              level: requestedLevel == 1 ? 1 : 2,
            ),
          );
        }
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const LandingPage(),
        );
      },
    );
  }
}
