import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/auth/auth_session.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/data/admin_repository.dart';
import 'features/pharmacist/data/pharmacist_repository.dart';
import 'features/staff/data/staff_task_repository.dart';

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
  late final StaffTaskController _staffTaskController;
  late final PharmacistController _pharmacistController;
  late final AdminController _adminController;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _authSession = widget.authSession ?? AuthSessionNotifier();
    _staffTaskController = StaffTaskController();
    _pharmacistController = PharmacistController();
    _adminController = AdminController();
    _router = createAppRouter(
      _authSession,
      staffTaskController: _staffTaskController,
      pharmacistController: _pharmacistController,
      adminController: _adminController,
    );

    if (!_authSession.isInitialized) {
      Future.microtask(_authSession.markInitialized);
    }
  }

  @override
  void dispose() {
    _router.dispose();
    _staffTaskController.dispose();
    _pharmacistController.dispose();
    _adminController.dispose();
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
