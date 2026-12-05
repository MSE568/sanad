import '../../features/auth_and_registration/presentation/bloc/auth_session_bloc.dart';
import 'route_names.dart';

/// RBAC, Authentication & Syndicate Audit Navigation Guard (`SANAD Master 02 & Master 07`).
/// Enforces:
/// 1. Unauthenticated users cannot access protected patient, caregiver, doctor, chat, or settings routes.
/// 2. Emergency SOS (`/sos/*`) remains reachable at all times (including lock-screen SOS widget).
/// 3. Unverified doctors (`status == AuthStatus.doctorPendingAudit`) are locked onto Screen 42 (`/doctor/pending-audit`).
/// 4. Strict role boundary isolation across `/patient/*`, `/caregiver/*`, and `/doctor/*`.
abstract final class RoleNavigationGuard {
  static bool isPublicOrEmergencyRoute(String location) {
    return location == RouteNames.splash ||
        location.startsWith('/onboarding') ||
        (location.startsWith('/auth') &&
            location != RouteNames.changePassword) ||
        location.startsWith('/sos');
  }

  static String homeForRole(SanadUserRole role) {
    switch (role) {
      case SanadUserRole.doctor:
        return RouteNames.doctorHome;
      case SanadUserRole.caregiver:
        return RouteNames.caregiverHome;
      case SanadUserRole.patient:
        return RouteNames.patientHome;
    }
  }

  static String? evaluateRedirect({
    required String targetLocation,
    required AuthSessionState authState,
  }) {
    final path = Uri.tryParse(targetLocation)?.path ?? targetLocation;
    if (path == '/' || path.isEmpty) {
      return RouteNames.splash;
    }

    // 1. Emergency SOS routes remain accessible at all times
    if (path.startsWith('/sos')) {
      return null;
    }

    // Redirect signed-in users away from public auth/splash/pending screens straight to their workspace
    if (authState.status == AuthStatus.authenticated &&
        (path == RouteNames.login ||
            path == RouteNames.splash ||
            path == RouteNames.roleSelection ||
            path == RouteNames.doctorPendingAudit ||
            path.startsWith('/onboarding') ||
            path.startsWith('/auth/register'))) {
      return homeForRole(authState.selectedRole);
    }

    // 2. Doctor Pending Syndicate Audit hard lock (Screen 42)
    if (authState.status == AuthStatus.doctorPendingAudit) {
      if (path == RouteNames.doctorPendingAudit ||
          path == RouteNames.login ||
          (path.startsWith('/auth/') && path != RouteNames.changePassword)) {
        return null;
      }
      return RouteNames.doctorPendingAudit;
    }

    // 3. Fail-closed unauthenticated redirect on all protected clinical & account routes
    if (authState.status != AuthStatus.authenticated) {
      if (isPublicOrEmergencyRoute(path)) {
        return null;
      }
      return RouteNames.login;
    }

    // 4. Role isolation for authenticated sessions
    switch (authState.selectedRole) {
      case SanadUserRole.patient:
        if (path.startsWith('/doctor/') || path.startsWith('/caregiver/')) {
          return RouteNames.patientHome;
        }
        return null;
      case SanadUserRole.caregiver:
        if (path.startsWith('/doctor/')) {
          return RouteNames.caregiverHome;
        }
        return null;
      case SanadUserRole.doctor:
        if (path.startsWith('/caregiver/')) {
          return RouteNames.doctorHome;
        }
        return null;
    }
  }
}
