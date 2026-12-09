import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/data/admin_repository.dart';
import '../../features/admin/presentation/admin_dashboard_screen.dart';
import '../../features/admin/presentation/admin_master_data_screen.dart';
import '../../features/admin/presentation/admin_order_detail_screen.dart';
import '../../features/admin/presentation/admin_orders_screen.dart';
import '../../features/admin/presentation/admin_packages_screen.dart';
import '../../features/admin/presentation/admin_promos_screen.dart';
import '../../features/admin/presentation/admin_reports_screen.dart';
import '../../features/admin/presentation/admin_settings_screen.dart';
import '../../features/admin/presentation/admin_shell.dart';
import '../../features/admin/presentation/admin_shifts_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/otp_verification_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/pharmacist/data/pharmacist_repository.dart';
import '../../features/pharmacist/presentation/pharmacist_history_screen.dart';
import '../../features/pharmacist/presentation/pharmacist_order_detail_screen.dart';
import '../../features/pharmacist/presentation/pharmacist_profile_screen.dart';
import '../../features/pharmacist/presentation/pharmacist_queue_screen.dart';
import '../../features/pharmacist/presentation/pharmacist_ready_screen.dart';
import '../../features/pharmacist/presentation/pharmacist_shell.dart';
import '../../features/staff/data/staff_task_repository.dart';
import '../../features/staff/presentation/courier_delivery_detail_screen.dart';
import '../../features/staff/presentation/staff_history_screen.dart';
import '../../features/staff/presentation/staff_profile_screen.dart';
import '../../features/staff/presentation/staff_shell.dart';
import '../../features/staff/presentation/staff_shifts_screen.dart';
import '../../features/staff/presentation/staff_task_detail_screen.dart';
import '../../features/staff/presentation/staff_tasks_screen.dart';
import '../../shared/widgets/role_tab_placeholder.dart';
import '../auth/auth_session.dart';

/// Builds the role-based [GoRouter] for all 7 KaritasCare user roles.
GoRouter createAppRouter(
  AuthSessionNotifier authSession, {
  StaffTaskController? staffTaskController,
  PharmacistController? pharmacistController,
  AdminController? adminController,
}) {
  final staffController = staffTaskController ?? StaffTaskController();
  final pharmacyController = pharmacistController ?? PharmacistController();
  final admController = adminController ?? AdminController();
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: authSession,
    redirect: (BuildContext context, GoRouterState state) {
      final location = state.matchedLocation;

      if (!authSession.isInitialized) {
        return location == '/splash' ? null : '/splash';
      }

      const publicAuthRoutes = {
        '/login',
        '/register',
        '/forgot-password',
        '/otp-verification',
      };

      final session = authSession.currentUser;
      if (session == null || !session.isActive) {
        return publicAuthRoutes.contains(location) ? null : '/login';
      }

      final role = session.role;
      if (location == '/splash' || publicAuthRoutes.contains(location)) {
        return role.homeRoute;
      }

      // Enforce strict role prefix isolation across shells.
      if (!location.startsWith(role.allowedPrefix)) {
        return role.homeRoute;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(authSession: authSession),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => RegisterScreen(authSession: authSession),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/otp-verification',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return OtpVerificationScreen(
            authSession: authSession,
            phoneNumber: (extra?['phoneNumber'] as String?) ?? '+62',
            verificationId: extra?['verificationId'] as String?,
            isPasswordReset: (extra?['isPasswordReset'] as bool?) ?? false,
          );
        },
      ),

      // Patient landing route (to be expanded by Fida in Fase 2–4).
      GoRoute(
        path: '/patient/home',
        builder: (context, state) => RoleTabPlaceholder(
          title: 'Beranda Pasien',
          subtitle: 'Area UI Pasien & Katalog Layanan (dikerjakan Fida di Fase 2).',
          icon: Icons.home_rounded,
          roleBadge: authSession.currentUser?.role.displayName,
          onSignOut: authSession.signOut,
        ),
      ),

      // Field Staff Shell: nurse, physiotherapist, lab_analyst, courier.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            StaffShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/staff/tasks',
                builder: (context, state) => StaffTasksScreen(
                  authSession: authSession,
                  controller: staffController,
                  pharmacistController: pharmacyController,
                ),
                routes: [
                  GoRoute(
                    path: ':bookingId',
                    builder: (context, state) => StaffTaskDetailScreen(
                      bookingId: state.pathParameters['bookingId']!,
                      controller: staffController,
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: '/staff/courier/:bookingId',
                builder: (context, state) => CourierDeliveryDetailScreen(
                  bookingId: state.pathParameters['bookingId']!,
                  pharmacistController: pharmacyController,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/staff/shifts',
                builder: (context, state) =>
                    StaffShiftsScreen(controller: staffController),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/staff/history',
                builder: (context, state) => StaffHistoryScreen(
                  authSession: authSession,
                  controller: staffController,
                  pharmacistController: pharmacyController,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/staff/profile',
                builder: (context, state) => StaffProfileScreen(
                  authSession: authSession,
                  controller: staffController,
                ),
              ),
            ],
          ),
        ],
      ),

      // Pharmacist Shell: pharmacist.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            PharmacistShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pharmacist/queue',
                builder: (context, state) =>
                    PharmacistQueueScreen(controller: pharmacyController),
              ),
              GoRoute(
                path: '/pharmacist/orders/:bookingId',
                builder: (context, state) => PharmacistOrderDetailScreen(
                  bookingId: state.pathParameters['bookingId']!,
                  controller: pharmacyController,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pharmacist/ready',
                builder: (context, state) =>
                    PharmacistReadyScreen(controller: pharmacyController),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pharmacist/history',
                builder: (context, state) =>
                    PharmacistHistoryScreen(controller: pharmacyController),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pharmacist/profile',
                builder: (context, state) =>
                    PharmacistProfileScreen(authSession: authSession),
              ),
            ],
          ),
        ],
      ),

      // Admin Shell: admin.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AdminShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/dashboard',
                builder: (context, state) => AdminDashboardScreen(
                  authSession: authSession,
                  controller: admController,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/orders',
                builder: (context, state) =>
                    AdminOrdersScreen(controller: admController),
                routes: [
                  GoRoute(
                    path: ':bookingId',
                    builder: (context, state) => AdminOrderDetailScreen(
                      bookingId: state.pathParameters['bookingId']!,
                      controller: admController,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/master-data',
                builder: (context, state) => const AdminMasterDataScreen(),
                routes: [
                  GoRoute(
                    path: 'packages',
                    builder: (context, state) =>
                        AdminPackagesScreen(controller: admController),
                  ),
                  GoRoute(
                    path: 'settings',
                    builder: (context, state) =>
                        AdminSettingsScreen(controller: admController),
                  ),
                  GoRoute(
                    path: 'promos',
                    builder: (context, state) =>
                        AdminPromosScreen(controller: admController),
                  ),
                  GoRoute(
                    path: 'shifts',
                    builder: (context, state) =>
                        AdminShiftsScreen(controller: admController),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/reports',
                builder: (context, state) =>
                    AdminReportsScreen(controller: admController),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
