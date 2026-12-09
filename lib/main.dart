import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/auth/auth_session.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KaritasCareApp());
}

class KaritasCareApp extends StatefulWidget {
  const KaritasCareApp({super.key, this.authSession});

  final AuthSessionNotifier? authSession;

  @override
  State<KaritasCareApp> createState() => _KaritasCareAppState();
}

class _KaritasCareAppState extends State<KaritasCareApp> {
  late final AuthSessionNotifier _authSession;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _authSession = widget.authSession ?? AuthSessionNotifier();
    _router = createAppRouter(_authSession);

    if (!_authSession.isInitialized) {
      Future.microtask(_authSession.markInitialized);
    }
  }

  @override
  void dispose() {
    _router.dispose();
    if (widget.authSession == null) {
      _authSession.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'KaritasCare',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: _router,
    );
  }
}
