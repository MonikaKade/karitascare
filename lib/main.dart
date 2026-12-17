
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/auth/auth_session.dart';
import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/data/admin_repository.dart';
import 'features/admin/data/firestore_admin_repository.dart';
import 'features/pharmacist/data/firestore_pharmacist_repository.dart';
import 'features/pharmacist/data/pharmacist_repository.dart';
import 'features/staff/data/firestore_staff_task_repository.dart';
import 'features/staff/data/staff_task_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  await bootstrapApp();
}

Future<void> bootstrapApp({AppConfig? config}) async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.current = config ?? AppConfig.fromEnvironment();
  AppConfig.firebaseInitializationError = null;

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (AppConfig.current.useFirebaseEmulator) {
      final emulatorHost = kIsWeb ? '127.0.0.1' : 'localhost';
      await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
      await FirebaseStorage.instance.useStorageEmulator(emulatorHost, 9199);
      FirebaseFunctions.instanceFor(region: 'asia-southeast2')
          .useFunctionsEmulator(emulatorHost, 5001);
    }
  } catch (error) {
    AppConfig.firebaseInitializationError =
        'Firebase gagal diinisialisasi: $error';
  }

  runApp(
    KaritasCareApp(
      config: AppConfig.current,
      splashDuration: const Duration(seconds: 2),
    ),
  );
}

class KaritasCareApp extends StatefulWidget {
  const KaritasCareApp({
    super.key,
    this.authSession,
    this.config,
    this.splashDuration = Duration.zero,
  });

  final AuthSessionNotifier? authSession;
  final AppConfig? config;
  final Duration splashDuration;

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

    final useFirestore = Firebase.apps.isNotEmpty;

    _authSession = widget.authSession ??
        AuthSessionNotifier(
          splashDuration: widget.splashDuration,
        );

    _staffTaskController = useFirestore
        ? StaffTaskController(
            firestoreRepository: FirestoreStaffTaskRepository(),
          )
        : StaffTaskController();

    _pharmacistController = useFirestore
        ? PharmacistController(
            repository: FirestorePharmacistRepository(),
          )
        : PharmacistController();

    _adminController = useFirestore
        ? AdminController(
            repository: FirestoreAdminRepository(),
          )
        : AdminController();

    _router = createAppRouter(
      _authSession,
      staffTaskController: _staffTaskController,
      pharmacistController: _pharmacistController,
      adminController: _adminController,
    );

    _authSession.startAuthListener();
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
    final activeConfig = widget.config ?? AppConfig.current;

    return MaterialApp.router(
      title: activeConfig.flavor.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: _router,
    );
  }
}
