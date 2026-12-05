import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'admin_verification_portal/pages/admin_doctor_certificates_review_page.dart';
import 'admin_verification_portal/pages/admin_support_tickets_and_sos_monitor.dart';
import 'admin_verification_portal/pages/admin_totp_2fa_login_page.dart';
import 'core/web_portal_session.dart';
import 'pharmacy_refill_portal/pages/pharmacy_refill_orders_dashboard_page.dart';

void main() {
  runApp(const SanadWebPortalsApp());
}

class SanadWebPortalsApp extends StatefulWidget {
  final String initialLocation;
  final WebPortalSession? session;

  const SanadWebPortalsApp({
    super.key,
    this.initialLocation = '/admin/login',
    this.session,
  });

  @override
  State<SanadWebPortalsApp> createState() => _SanadWebPortalsAppState();
}

class _SanadWebPortalsAppState extends State<SanadWebPortalsApp> {
  late final WebPortalSession _session = widget.session ?? WebPortalSession();
  late final bool _ownsSession = widget.session == null;

  late final GoRouter _router = GoRouter(
    initialLocation: widget.initialLocation,
    refreshListenable: _session,
    redirect: (context, state) {
      final path = state.uri.path;
      if (path == '/' || path.isEmpty) {
        return '/admin/login';
      }
      final isLogin = path == '/admin/login';
      final isAdminArea = path.startsWith('/admin/') && !isLogin;
      final isPharmacyArea = path.startsWith('/pharmacy/');

      if (isAdminArea && !_session.isAdminAuthenticatedWithTotp) {
        return '/admin/login';
      }
      if (isPharmacyArea && !_session.isPharmacyAuthenticated) {
        return '/admin/login?portal=pharmacy';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => '/admin/login',
      ),
      GoRoute(
        path: '/admin/login',
        builder: (context, state) => AdminTotp2faLoginPage(
          session: _session,
          initialPortalTab: state.uri.queryParameters['portal'] == 'pharmacy'
              ? PortalLoginTab.pharmacy
              : PortalLoginTab.admin,
          onAuthenticatedAdmin: () => context.go('/admin/verifications'),
          onAuthenticatedPharmacy: () => context.go('/pharmacy/orders'),
        ),
      ),
      GoRoute(
        path: '/admin/verifications',
        builder: (context, state) =>
            AdminDoctorCertificatesReviewPage(session: _session),
      ),
      GoRoute(
        path: '/admin/sos-monitor',
        builder: (context, state) =>
            AdminSupportTicketsAndSosMonitor(session: _session),
      ),
      GoRoute(
        path: '/pharmacy/orders',
        builder: (context, state) =>
            PharmacyRefillOrdersDashboardPage(session: _session),
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    if (_ownsSession) {
      _session.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'بوابات سَنَد الويب (v2.5.0-Audited)',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Cairo',
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00254E),
          primary: const Color(0xFF00254E),
          secondary: const Color(0xFFF0BF56),
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F9FB),
      ),
      routerConfig: _router,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}
