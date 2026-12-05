import 'package:bloc/bloc.dart';
import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/repositories/sanad_offline_first_repository.dart';
import '../../../../core/services/firebase_client_service.dart';
import 'auth_session_bloc.dart';

sealed class OtpRecoveryEvent extends Equatable {
  const OtpRecoveryEvent();
  @override
  List<Object?> get props => [];
}

class OtpSessionConfigured extends OtpRecoveryEvent {
  final String? userId;
  final String phoneE164;
  final bool usesFirebaseOtp;
  const OtpSessionConfigured({
    this.userId,
    required this.phoneE164,
    this.usesFirebaseOtp = false,
  });
  @override
  List<Object?> get props => [userId, phoneE164, usesFirebaseOtp];
}

class ForgotPasswordCodeRequested extends OtpRecoveryEvent {
  final String identifier;
  const ForgotPasswordCodeRequested(this.identifier);
  @override
  List<Object?> get props => [identifier];
}

class CaregiverRecoveryAlertSent extends OtpRecoveryEvent {
  final String identifier;
  const CaregiverRecoveryAlertSent(this.identifier);
  @override
  List<Object?> get props => [identifier];
}

class OtpCodeVerified extends OtpRecoveryEvent {
  final String otpCode;
  final bool isPasswordResetFlow;
  final String? userId;
  final String? phoneE164;
  final bool? usesFirebaseOtp;
  const OtpCodeVerified({
    required this.otpCode,
    this.isPasswordResetFlow = false,
    this.userId,
    this.phoneE164,
    this.usesFirebaseOtp,
  });
  @override
  List<Object?> get props => [
        otpCode,
        isPasswordResetFlow,
        userId,
        phoneE164,
        usesFirebaseOtp,
      ];
}

class OtpResendRequested extends OtpRecoveryEvent {
  final String? userId;
  final String? phoneE164;
  const OtpResendRequested({this.userId, this.phoneE164});
  @override
  List<Object?> get props => [userId, phoneE164];
}

class NewPasswordSaved extends OtpRecoveryEvent {
  final String newPassword;
  final String confirmPassword;
  const NewPasswordSaved({
    required this.newPassword,
    required this.confirmPassword,
  });
  @override
  List<Object?> get props => [newPassword, confirmPassword];
}

class OtpRecoveryResetRequested extends OtpRecoveryEvent {
  const OtpRecoveryResetRequested();
}

class ChangePasswordSubmitted extends OtpRecoveryEvent {
  final String currentPassword;
  final String newPassword;
  final String confirmPassword;
  const ChangePasswordSubmitted({
    required this.currentPassword,
    required this.newPassword,
    required this.confirmPassword,
  });
  @override
  List<Object?> get props => [currentPassword, newPassword, confirmPassword];
}

class OtpRecoveryState extends Equatable {
  final String destinationMasked;
  final String? activeUserId;
  final String? activePhoneE164;
  final String? verifiedOtpOrFirebaseToken;
  final bool usesFirebaseOtp;
  final bool isSubmitting;
  final bool codeDispatched;
  final bool caregiverNotified;
  final bool otpVerified;
  final bool passwordResetCompleted;
  final int resendCountThisHour;
  final String? feedbackMessageAr;
  final bool isError;

  const OtpRecoveryState({
    this.destinationMasked = '',
    this.activeUserId,
    this.activePhoneE164,
    this.verifiedOtpOrFirebaseToken,
    this.usesFirebaseOtp = false,
    this.isSubmitting = false,
    this.codeDispatched = false,
    this.caregiverNotified = false,
    this.otpVerified = false,
    this.passwordResetCompleted = false,
    this.resendCountThisHour = 0,
    this.feedbackMessageAr,
    this.isError = false,
  });

  OtpRecoveryState copyWith({
    String? destinationMasked,
    String? activeUserId,
    String? activePhoneE164,
    String? verifiedOtpOrFirebaseToken,
    bool? usesFirebaseOtp,
    bool? isSubmitting,
    bool? codeDispatched,
    bool? caregiverNotified,
    bool? otpVerified,
    bool? passwordResetCompleted,
    int? resendCountThisHour,
    String? feedbackMessageAr,
    bool? isError,
  }) {
    return OtpRecoveryState(
      destinationMasked: destinationMasked ?? this.destinationMasked,
      activeUserId: activeUserId ?? this.activeUserId,
      activePhoneE164: activePhoneE164 ?? this.activePhoneE164,
      verifiedOtpOrFirebaseToken:
          verifiedOtpOrFirebaseToken ?? this.verifiedOtpOrFirebaseToken,
      usesFirebaseOtp: usesFirebaseOtp ?? this.usesFirebaseOtp,
      isSubmitting: isSubmitting ?? false,
      codeDispatched: codeDispatched ?? false,
      caregiverNotified: caregiverNotified ?? false,
      otpVerified: otpVerified ?? false,
      passwordResetCompleted: passwordResetCompleted ?? false,
      resendCountThisHour: resendCountThisHour ?? this.resendCountThisHour,
      feedbackMessageAr: feedbackMessageAr,
      isError: isError ?? false,
    );
  }

  @override
  List<Object?> get props => [
        destinationMasked,
        activeUserId,
        activePhoneE164,
        verifiedOtpOrFirebaseToken,
        usesFirebaseOtp,
        isSubmitting,
        codeDispatched,
        caregiverNotified,
        otpVerified,
        passwordResetCompleted,
        resendCountThisHour,
        feedbackMessageAr,
        isError,
      ];
}

/// [Bloc 05] OtpAndRecoveryBloc — Covers Screens 8, 7, 2, 13 (`droppable()`).
/// Executes real Firebase Phone Auth OTP / backend OTP verification, caregiver alert dispatch,
/// and authenticated password resets/changes.
class OtpAndRecoveryBloc extends Bloc<OtpRecoveryEvent, OtpRecoveryState> {
  OtpAndRecoveryBloc() : super(const OtpRecoveryState()) {
    on<OtpRecoveryResetRequested>((_, emit) {
      emit(const OtpRecoveryState());
    });
    on<OtpSessionConfigured>((e, emit) {
      emit(state.copyWith(
        activeUserId: e.userId,
        activePhoneE164: e.phoneE164,
        destinationMasked: _maskPhone(e.phoneE164),
        usesFirebaseOtp: e.usesFirebaseOtp,
        otpVerified: false,
      ));
    });
    on<ForgotPasswordCodeRequested>(
      _onForgotRequested,
      transformer: droppable(),
    );
    on<CaregiverRecoveryAlertSent>(
      _onCaregiverNotified,
      transformer: droppable(),
    );
    on<OtpCodeVerified>(_onOtpVerified, transformer: droppable());
    on<OtpResendRequested>(_onOtpResend, transformer: droppable());
    on<NewPasswordSaved>(_onNewPasswordSaved, transformer: droppable());
    on<ChangePasswordSubmitted>(
      _onChangePasswordSubmitted,
      transformer: droppable(),
    );
  }

  static String _maskPhone(String trimmed) {
    if (trimmed.contains('@')) {
      final parts = trimmed.split('@');
      return '${parts.first.substring(0, parts.first.length >= 2 ? 2 : 1)}***@${parts.last}';
    }
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) {
      return '+20 1* *** ${digits.substring(digits.length - 4)}';
    }
    return trimmed;
  }

  String _errMsg(Object e, String fallback) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['detail'] != null) return d['detail'].toString();
      if (e.response == null) {
        return 'تعذر إتمام الطلب حالياً؛ حاول مرة أخرى.';
      }
    }
    return fallback;
  }

  Future<void> _onForgotRequested(
    ForgotPasswordCodeRequested event,
    Emitter<OtpRecoveryState> emit,
  ) async {
    final trimmed = event.identifier.trim();
    final phoneE164 = AuthSessionBloc.normalizeEgyptPhoneE164(trimmed);
    if (trimmed.contains('@') ||
        !RegExp(r'^\+201[0125]\d{8}$').hasMatch(phoneE164)) {
      emit(state.copyWith(
        codeDispatched: false,
        isError: true,
        feedbackMessageAr:
            'يرجى إدخال رقم هاتف مصري مسجل (+20 1X XXXX XXXX) لاستلام كود التحقق عبر SMS.',
      ));
      return;
    }

    final dest = _maskPhone(phoneE164);
    if (!SanadServiceLocator.kOtpVerificationEnabled &&
        !SanadServiceLocator.kLocalStandaloneMode) {
      emit(state.copyWith(
        activePhoneE164: phoneE164,
        destinationMasked: dest,
        codeDispatched: false,
        isError: true,
        feedbackMessageAr:
            'خدمة رموز SMS متوقفة حالياً مؤقتاً؛ استخدم زر «إرسال تنبيه للمرافق العائلي» أو تواصل مع الدعم 19800.',
      ));
      return;
    }

    emit(state.copyWith(isSubmitting: true));

    bool fbSent = false;
    if (!SanadServiceLocator.kLocalStandaloneMode &&
        sl.isRegistered<FirebaseClientService>() &&
        sl<FirebaseClientService>().isAvailable) {
      final fb = await sl<FirebaseClientService>().sendPhoneOtp(
        e164Phone: phoneE164,
      );
      fbSent = fb.sent;
    }

    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      try {
        await sl<SanadOfflineFirstRepository>().resendOtpCode(
          phoneE164: phoneE164,
        );
      } catch (e) {
        if (!fbSent) {
          emit(state.copyWith(
            codeDispatched: false,
            isError: true,
            feedbackMessageAr: _errMsg(e, 'تعذر إرسال كود التحقق.'),
          ));
          return;
        }
      }
    }

    emit(state.copyWith(
      activePhoneE164: phoneE164,
      destinationMasked: dest,
      usesFirebaseOtp: fbSent,
      codeDispatched: true,
      otpVerified: false,
      isError: false,
      feedbackMessageAr: 'تم إرسال كود التحقق بنجاح إلى $dest.',
    ));
  }

  Future<void> _onCaregiverNotified(
    CaregiverRecoveryAlertSent event,
    Emitter<OtpRecoveryState> emit,
  ) async {
    if (event.identifier.trim().length < 5) {
      emit(state.copyWith(
        isError: true,
        feedbackMessageAr:
            'يرجى إدخال رقم هاتفك أو بريدك أولاً لإرسال تنبيه المساعدة للمرافق.',
      ));
      return;
    }
    final phoneE164 =
        AuthSessionBloc.normalizeEgyptPhoneE164(event.identifier);
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      try {
        await sl<SanadOfflineFirstRepository>()
            .notifyCaregiverForRecovery(phoneE164);
      } catch (_) {}
    }
    emit(state.copyWith(
      caregiverNotified: true,
      isError: false,
      feedbackMessageAr:
          'إذا كان الحساب مسجلاً ومرتبطاً بمرافق عائلي، فقد تم إرسال تنبيه المساعدة له بنجاح.',
    ));
  }

  Future<void> _onOtpResend(
    OtpResendRequested event,
    Emitter<OtpRecoveryState> emit,
  ) async {
    if (state.resendCountThisHour >= 3) {
      emit(state.copyWith(
        isError: true,
        feedbackMessageAr:
            'تم بلوغ الحد الأقصى لإعادة الإرسال (3 مرات في الساعة). يرجى الانتظار أو الاتصال بالدعم 19800.',
      ));
      return;
    }
    final uid = event.userId ?? state.activeUserId;
    final phone = event.phoneE164 ?? state.activePhoneE164;

    if (!SanadServiceLocator.kLocalStandaloneMode &&
        sl.isRegistered<FirebaseClientService>() &&
        sl<FirebaseClientService>().isAvailable &&
        phone != null &&
        phone.isNotEmpty) {
      await sl<FirebaseClientService>().sendPhoneOtp(
        e164Phone: phone,
        forceResend: true,
      );
    }
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      try {
        await sl<SanadOfflineFirstRepository>().resendOtpCode(
          userId: uid,
          phoneE164: phone,
        );
      } catch (e) {
        emit(state.copyWith(
          isError: true,
          feedbackMessageAr: _errMsg(
            e,
            'تعذر إعادة إرسال كود التحقق؛ تحقق من بيانات الحساب وحاول مرة أخرى.',
          ),
        ));
        return;
      }
    }
    emit(state.copyWith(
      resendCountThisHour: state.resendCountThisHour + 1,
      isError: false,
      feedbackMessageAr: 'تم إعادة إرسال كود تحقق جديد بنجاح.',
    ));
  }

  Future<void> _onOtpVerified(
    OtpCodeVerified event,
    Emitter<OtpRecoveryState> emit,
  ) async {
    final code = event.otpCode.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      emit(state.copyWith(
        otpVerified: false,
        isError: true,
        feedbackMessageAr: 'يرجى إدخال كود التحقق كاملاً (6 أرقام).',
      ));
      return;
    }

    emit(state.copyWith(isSubmitting: true));
    final useFirebase = event.usesFirebaseOtp ?? state.usesFirebaseOtp;

    if (!SanadServiceLocator.kLocalStandaloneMode &&
        useFirebase &&
        sl.isRegistered<FirebaseClientService>() &&
        sl<FirebaseClientService>().isAvailable) {
      final fbRes = await sl<FirebaseClientService>().verifySmsOtp(smsCode: code);
      if (fbRes.firebaseIdToken == null) {
        emit(state.copyWith(
          otpVerified: false,
          isError: true,
          feedbackMessageAr: fbRes.errorAr ?? 'كود التحقق غير صحيح.',
        ));
        return;
      }
      if (!event.isPasswordResetFlow &&
          sl.isRegistered<SanadOfflineFirstRepository>()) {
        try {
          await sl<SanadOfflineFirstRepository>().exchangeFirebaseIdToken(
            firebaseIdToken: fbRes.firebaseIdToken!,
          );
        } catch (e) {
          emit(state.copyWith(
            otpVerified: false,
            isError: true,
            feedbackMessageAr: _errMsg(e, 'فشل ربط حساب Firebase بالخادم.'),
          ));
          return;
        }
      }
      emit(state.copyWith(
        otpVerified: true,
        verifiedOtpOrFirebaseToken: fbRes.firebaseIdToken,
        isError: false,
        feedbackMessageAr: 'تم التحقق من الكود عبر Firebase بنجاح.',
      ));
      return;
    }

    if (event.isPasswordResetFlow) {
      // Backend `/auth/password/reset` verifies OTP atomically with new password
      emit(state.copyWith(
        otpVerified: true,
        verifiedOtpOrFirebaseToken: code,
        isError: false,
        feedbackMessageAr: 'تم استلام الكود؛ أدخل كلمة المرور الجديدة.',
      ));
      return;
    }

    final uid = event.userId ?? state.activeUserId;
    if (uid == null || uid.isEmpty) {
      emit(state.copyWith(
        otpVerified: false,
        isError: true,
        feedbackMessageAr: 'انتهت جلسة التحقق؛ يرجى إعادة طلب الرمز.',
      ));
      return;
    }

    try {
      if (sl.isRegistered<SanadOfflineFirstRepository>()) {
        await sl<SanadOfflineFirstRepository>().verifyOtpCode(
          userId: uid,
          otpCode: code,
        );
      }
      emit(state.copyWith(
        otpVerified: true,
        verifiedOtpOrFirebaseToken: code,
        isError: false,
        feedbackMessageAr: 'تم التحقق من الكود بنجاح.',
      ));
    } catch (e) {
      emit(state.copyWith(
        otpVerified: false,
        isError: true,
        feedbackMessageAr: _errMsg(e, 'كود التحقق غير صحيح أو منتهي الصلاحية.'),
      ));
    }
  }

  Future<void> _onNewPasswordSaved(
    NewPasswordSaved event,
    Emitter<OtpRecoveryState> emit,
  ) async {
    final hasLetter = RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(event.newPassword);
    final hasDigit = RegExp(r'\d').hasMatch(event.newPassword);
    if (event.newPassword.length < 8 ||
        !hasLetter ||
        !hasDigit ||
        event.newPassword != event.confirmPassword) {
      emit(state.copyWith(
        passwordResetCompleted: false,
        isError: true,
        feedbackMessageAr: 'يرجى استيفاء شروط كلمة المرور وتطابق التأكيد.',
      ));
      return;
    }

    emit(state.copyWith(isSubmitting: true));
    if (sl.isRegistered<SanadOfflineFirstRepository>() &&
        state.activePhoneE164 != null &&
        state.verifiedOtpOrFirebaseToken != null) {
      try {
        final tokenOrCode = state.verifiedOtpOrFirebaseToken!;
        await sl<SanadOfflineFirstRepository>().resetPasswordWithOtpOrFirebase(
          phoneE164: state.activePhoneE164!,
          newPassword: event.newPassword,
          firebaseIdToken: state.usesFirebaseOtp ? tokenOrCode : null,
          otpCode: state.usesFirebaseOtp ? null : tokenOrCode,
        );
      } catch (e) {
        emit(state.copyWith(
          passwordResetCompleted: false,
          isError: true,
          feedbackMessageAr: _errMsg(e, 'تعذر حفظ كلمة المرور الجديدة؛ تحقق من الرمز.'),
        ));
        return;
      }
    }

    emit(state.copyWith(
      passwordResetCompleted: true,
      isError: false,
      feedbackMessageAr: 'تم حفظ كلمة المرور الجديدة بنجاح.',
    ));
  }

  Future<void> _onChangePasswordSubmitted(
    ChangePasswordSubmitted event,
    Emitter<OtpRecoveryState> emit,
  ) async {
    if (event.currentPassword.length < 6) {
      emit(state.copyWith(
        passwordResetCompleted: false,
        isError: true,
        feedbackMessageAr: 'يرجى إدخال كلمة المرور الحالية بشكل صحيح.',
      ));
      return;
    }
    if (event.newPassword == event.currentPassword) {
      emit(state.copyWith(
        passwordResetCompleted: false,
        isError: true,
        feedbackMessageAr: 'يجب أن تختلف كلمة المرور الجديدة عن الحالية.',
      ));
      return;
    }
    final hasLetter = RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(event.newPassword);
    final hasDigit = RegExp(r'\d').hasMatch(event.newPassword);
    if (event.newPassword.length < 8 ||
        !hasLetter ||
        !hasDigit ||
        event.newPassword != event.confirmPassword) {
      emit(state.copyWith(
        passwordResetCompleted: false,
        isError: true,
        feedbackMessageAr: 'يرجى استيفاء شروط كلمة المرور وتطابق التأكيد.',
      ));
      return;
    }

    emit(state.copyWith(isSubmitting: true));
    if (sl.isRegistered<SanadOfflineFirstRepository>()) {
      try {
        await sl<SanadOfflineFirstRepository>().changePassword(
          currentPassword: event.currentPassword,
          newPassword: event.newPassword,
        );
      } catch (e) {
        emit(state.copyWith(
          passwordResetCompleted: false,
          isError: true,
          feedbackMessageAr: _errMsg(e, 'كلمة المرور الحالية غير صحيحة.'),
        ));
        return;
      }
    }
    emit(state.copyWith(
      passwordResetCompleted: true,
      isError: false,
      feedbackMessageAr: 'تم تغيير كلمة المرور بنجاح.',
    ));
  }
}
