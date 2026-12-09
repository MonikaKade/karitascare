import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/presentation/admin_shell.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/splash_screen.dart';
import '../../features/pharmacist/presentation/pharmacist_shell.dart';
import '../../features/staff/presentation/staff_shell.dart';
import '../../shared/widgets/role_tab_placeholder.dart';
import '../auth/auth_session.dart';

/// Builds the role-based [GoRouter] for all 7 KaritasCare user roles.
GoRouter createAppRouter(AuthSessionNotifier authSession) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: authSession,
    redirect: (BuildContext context, GoRouterState state) {
      final location = state.matchedLocation;

      if (!authSession.isInitialized) {
        return location == '/splash' ? null : '/splash';
      }

      final session = authSession.currentUser;
      if (session == null || !session.isActive) {
        return location == '/login' ? null : '/login';
      }

      final role = session.role;
      if (location == '/splash' || location == '/login') {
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
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Daftar Tugas',
                  subtitle: 'Daftar kunjungan & toggle ketersediaan petugas.',
                  icon: Icons.assignment_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/staff/shifts',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Jadwal Shift',
                  subtitle: 'Jadwal dinas mingguan petugas RS Karitas Weetabula.',
                  icon: Icons.calendar_today_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/staff/history',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Riwayat Tugas',
                  subtitle: 'Riwayat kunjungan & pengantaran yang telah selesai.',
                  icon: Icons.history_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/staff/profile',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Profil Petugas',
                  subtitle: 'Informasi akun petugas, nomor STR/SIP, dan keluar.',
                  icon: Icons.person_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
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
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Antrean Resep',
                  subtitle: 'Verifikasi resep & input rincian harga obat pasien.',
                  icon: Icons.receipt_long_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pharmacist/ready',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Siap Kirim',
                  subtitle: 'Penyiapan paket obat & pemicu auto-matching kurir RS.',
                  icon: Icons.local_shipping_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pharmacist/history',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Riwayat Farmasi',
                  subtitle: 'Riwayat pesanan Home Farmasi yang telah diproses.',
                  icon: Icons.history_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pharmacist/profile',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Profil Farmasi',
                  subtitle: 'Informasi akun Petugas Farmasi dan keluar.',
                  icon: Icons.person_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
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
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Dashboard Admin',
                  subtitle: 'Ringkasan operasional harian & verifikasi dokumen/QRIS.',
                  icon: Icons.dashboard_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/orders',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Monitoring Pesanan',
                  subtitle: 'Daftar seluruh pesanan Home Care real-time.',
                  icon: Icons.list_alt_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/master-data',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Kelola Data',
                  subtitle: 'Paket layanan, tarif ongkir/km, promo, dan jadwal shift.',
                  icon: Icons.tune_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/reports',
                builder: (context, state) => RoleTabPlaceholder(
                  title: 'Laporan SIMRS',
                  subtitle: 'Ekspor rekapitulasi tindakan & hasil lab ke CSV/PDF.',
                  icon: Icons.file_download_rounded,
                  roleBadge: authSession.currentUser?.role.displayName,
                  onSignOut: authSession.signOut,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
