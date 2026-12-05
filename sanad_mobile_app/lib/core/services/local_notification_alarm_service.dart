import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:just_audio/just_audio.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../storage/hive/adapters/sanad_hive_models.dart';
import '../storage/hive/hive_box_names.dart';
import '../storage/hive/hive_initializer.dart';
import 'audio_session_coordinator.dart';
import 'tts_voice_service.dart';

const FlutterSecureStorage _notifPrefStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
);

@pragma('vm:entry-point')
Future<void> sanadBackgroundNotificationResponseHandler(
  NotificationResponse details,
) async {
  final actionId = (details.actionId ?? 'TAP').trim();
  final payload = (details.payload ?? '').trim();
  if (actionId == 'SNOOZE' && payload.startsWith('DOSE:')) {
    try {
      tz_data.initializeTimeZones();
      final cairo = tz.getLocation('Africa/Cairo');
      tz.setLocalLocation(cairo);
      final parts = payload.split(':');
      final scheduleId = parts.length > 1 ? parts[1] : payload;
      final plugin = FlutterLocalNotificationsPlugin();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await plugin.initialize(settings);
      final snoozedAt = tz.TZDateTime.now(cairo).add(
        const Duration(minutes: LocalNotificationAlarmService.snoozeStepMinutes),
      );
      const detailsNotif = NotificationDetails(
        android: AndroidNotificationDetails(
          LocalNotificationAlarmService.medAlarmChannelId,
          'تنبيهات مواعيد الأدوية',
          importance: Importance.max,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      );
      try {
        await plugin.zonedSchedule(
          (scheduleId.hashCode ^ 0x55AA) & 0x7FFFFFFF,
          'تذكير مؤجل — سَنَد',
          'حان الآن موعد الجرعة بعد التأجيل (١٥ دقيقة)',
          snoozedAt,
          detailsNotif,
          payload: payload,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {
        await plugin.zonedSchedule(
          (scheduleId.hashCode ^ 0x55AA) & 0x7FFFFFFF,
          'تذكير مؤجل — سَنَد',
          'حان الآن موعد الجرعة بعد التأجيل (١٥ دقيقة)',
          snoozedAt,
          detailsNotif,
          payload: payload,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    } catch (_) {}
  }
  if (payload.isNotEmpty) {
    try {
      await _notifPrefStorage.write(
        key: 'sanad_pending_bg_notif_action',
        value: '$actionId|$payload',
      );
    } catch (_) {}
  }
}

class ScheduledMedicationAlarm {
  final String scheduleId;
  final String medicationNameAr;
  final String localTimeHhMm;
  final int snoozeCount;

  const ScheduledMedicationAlarm({
    required this.scheduleId,
    required this.medicationNameAr,
    required this.localTimeHhMm,
    this.snoozeCount = 0,
  });
}

/// Exact Medication Alarm & Direct-Boot Safe Audio Alert Service (`SANAD_06 & SANAD_17 Problem 2`).
/// Uses IANA `Africa/Cairo` timezone and `flutter_local_notifications` exact alarms.
class LocalNotificationAlarmService {
  static const int maxSnoozesAllowed = 2;
  static const int snoozeStepMinutes = 15;
  static const String medAlarmChannelId = 'sanad_med_alarms';
  static const String sosAlertChannelId = 'sanad_sos_alerts';

  final AudioPlayer _alarmPlayer;
  final TtsVoiceService _ttsService;
  final SanadAudioSessionCoordinator _audioCoordinator;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Map<String, ScheduledMedicationAlarm> _scheduledAlarms = {};
  final StreamController<({String actionId, String? payload})>
      _actionController =
      StreamController<({String actionId, String? payload})>.broadcast();

  bool _tzInitialized = false;
  bool _notificationsInitialized = false;

  LocalNotificationAlarmService(
    this._alarmPlayer,
    this._ttsService,
    this._audioCoordinator,
  );

  Stream<({String actionId, String? payload})> get notificationActions =>
      _actionController.stream;

  void ensureCairoTimezoneInitialized() {
    if (_tzInitialized) return;
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
    _tzInitialized = true;
  }

  Future<void> initializeNotifications() async {
    ensureCairoTimezoneInitialized();
    if (_notificationsInitialized) return;
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (details) {
          _actionController.add((
            actionId: details.actionId ?? 'TAP',
            payload: details.payload,
          ));
        },
        onDidReceiveBackgroundNotificationResponse:
            sanadBackgroundNotificationResponseHandler,
      );

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          medAlarmChannelId,
          'تنبيهات مواعيد الأدوية',
          description: 'تنبيهات دقيقة لمواعيد جرعات الأدوية اليومية',
          importance: Importance.max,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          sosAlertChannelId,
          'تنبيهات الطوارئ SOS',
          description: 'تنبيهات الطوارئ العاجلة والتواصل الطبي',
          importance: Importance.max,
        ),
      );
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
      _notificationsInitialized = true;
    } catch (_) {}
  }

  Future<({String actionId, String? payload})?>
      consumePendingBackgroundAction() async {
    try {
      final raw =
          await _notifPrefStorage.read(key: 'sanad_pending_bg_notif_action');
      if (raw == null || raw.isEmpty) return null;
      await _notifPrefStorage.delete(key: 'sanad_pending_bg_notif_action');
      final sep = raw.indexOf('|');
      if (sep < 0) return (actionId: raw, payload: null);
      final actionId = raw.substring(0, sep);
      final payload = raw.substring(sep + 1);
      return (
        actionId: actionId.isEmpty ? 'TAP' : actionId,
        payload: payload.isEmpty ? null : payload,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> _areMedRemindersEnabled() async {
    try {
      final val = await _notifPrefStorage.read(key: 'sanad_pref_med_rem');
      return val != 'false';
    } catch (_) {
      return true;
    }
  }

  Future<void> _zonedScheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledTime,
    required NotificationDetails details,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduledTime,
        details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: matchDateTimeComponents,
      );
    } catch (_) {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduledTime,
        details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: matchDateTimeComponents,
      );
    }
  }

  tz.TZDateTime computeNextCairoOccurrence(String hhMm) {
    ensureCairoTimezoneInitialized();
    final parts = hhMm.split(':');
    final hour = int.tryParse(parts.first) ?? 8;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final cairo = tz.getLocation('Africa/Cairo');
    final now = tz.TZDateTime.now(cairo);
    var candidate =
        tz.TZDateTime(cairo, now.year, now.month, now.day, hour, minute);
    if (candidate.isBefore(now)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  Future<void> scheduleDailyMedicationAlarm({
    required String scheduleId,
    required String medicationNameAr,
    required String localTimeHhMm,
    String? medicationId,
  }) async {
    ensureCairoTimezoneInitialized();
    if (!await _areMedRemindersEnabled()) {
      await cancelMedicationAlarm(scheduleId);
      return;
    }
    _scheduledAlarms[scheduleId] = ScheduledMedicationAlarm(
      scheduleId: scheduleId,
      medicationNameAr: medicationNameAr,
      localTimeHhMm: localTimeHhMm,
    );

    if (!_notificationsInitialized) return;
    try {
      final scheduledTime = computeNextCairoOccurrence(localTimeHhMm);
      final notifId = scheduleId.hashCode & 0x7FFFFFFF;
      await _zonedScheduleWithFallback(
        id: notifId,
        title: 'موعد الدواء — سَنَد',
        body: 'حان الآن موعد تناول $medicationNameAr ($localTimeHhMm)',
        scheduledTime: scheduledTime,
        details: const NotificationDetails(
          android: AndroidNotificationDetails(
            medAlarmChannelId,
            'تنبيهات مواعيد الأدوية',
            channelDescription: 'تنبيهات دقيقة لمواعيد جرعات الأدوية اليومية',
            importance: Importance.max,
            priority: Priority.high,
            actions: [
              AndroidNotificationAction(
                'TAKEN',
                'أخذت الجرعة',
                showsUserInterface: true,
              ),
              AndroidNotificationAction(
                'SNOOZE',
                'تأجيل 15 دقيقة',
                showsUserInterface: false,
              ),
            ],
          ),
          iOS: DarwinNotificationDetails(presentSound: true, presentAlert: true),
        ),
        payload: 'DOSE:$scheduleId:${medicationId ?? ""}',
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {}
  }

  Future<void> cancelMedicationAlarm(String scheduleId) async {
    _scheduledAlarms.remove(scheduleId);
    if (!_notificationsInitialized) return;
    try {
      await _plugin.cancel(scheduleId.hashCode & 0x7FFFFFFF);
      await _plugin.cancel((scheduleId.hashCode ^ 0x55AA) & 0x7FFFFFFF);
    } catch (_) {}
  }

  Future<void> cancelAllAlarms() async {
    _scheduledAlarms.clear();
    if (!_notificationsInitialized) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

  Future<void> showImmediateAlertNotification({
    required String title,
    required String body,
    String? payload,
    bool isEmergency = false,
  }) async {
    if (!_notificationsInitialized) await initializeNotifications();
    try {
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            isEmergency ? sosAlertChannelId : medAlarmChannelId,
            isEmergency ? 'تنبيهات الطوارئ SOS' : 'تنبيهات سَنَد',
            importance: Importance.max,
            priority: Priority.high,
            fullScreenIntent: isEmergency,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        payload: payload,
      );
    } catch (_) {}
  }

  bool canSnooze(String scheduleId) {
    final existing = _scheduledAlarms[scheduleId];
    return (existing?.snoozeCount ?? 0) < maxSnoozesAllowed;
  }

  bool snooze15Minutes(String scheduleId) {
    ensureCairoTimezoneInitialized();
    var existing = _scheduledAlarms[scheduleId];
    if (existing == null &&
        SanadHiveInitializer.isReady &&
        Hive.isBoxOpen(HiveBoxNames.doseSchedules) &&
        Hive.isBoxOpen(HiveBoxNames.medications)) {
      final sched =
          Hive.box<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules).get(scheduleId);
      if (sched != null) {
        final med =
            Hive.box<MedicationHiveModel>(HiveBoxNames.medications).get(sched.medicationId);
        existing = ScheduledMedicationAlarm(
          scheduleId: sched.id,
          medicationNameAr: med?.tradeNameAr ?? 'جرعة الدواء',
          localTimeHhMm: sched.scheduledLocalTime,
        );
      }
    }
    existing ??= ScheduledMedicationAlarm(
      scheduleId: scheduleId,
      medicationNameAr: 'جرعة الدواء المجدولة',
      localTimeHhMm: '08:00',
    );
    if (existing.snoozeCount >= maxSnoozesAllowed) {
      return false;
    }
    _scheduledAlarms[scheduleId] = ScheduledMedicationAlarm(
      scheduleId: existing.scheduleId,
      medicationNameAr: existing.medicationNameAr,
      localTimeHhMm: existing.localTimeHhMm,
      snoozeCount: existing.snoozeCount + 1,
    );
    if (_notificationsInitialized) {
      final cairo = tz.getLocation('Africa/Cairo');
      final snoozedAt = tz.TZDateTime.now(cairo)
          .add(const Duration(minutes: snoozeStepMinutes));
      unawaited(
        _zonedScheduleWithFallback(
          id: (scheduleId.hashCode ^ 0x55AA) & 0x7FFFFFFF,
          title: 'تذكير مؤجل — سَنَد',
          body: 'حان موعد تناول ${existing.medicationNameAr} بعد التأجيل',
          scheduledTime: snoozedAt,
          details: const NotificationDetails(
            android: AndroidNotificationDetails(
              medAlarmChannelId,
              'تنبيهات مواعيد الأدوية',
              importance: Importance.max,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
          ),
          payload: 'DOSE:$scheduleId:',
        ),
      );
    }
    return true;
  }

  /// Plays elderly-friendly alarm chime + spoken prompt. In Android Direct-Boot locked mode,
  /// speaks a privacy-safe generic reminder without reading encrypted PHI (`SANAD_17 Problem 2`).
  Future<void> triggerAudibleMedicationReminder({
    required HiveInitResult hiveMode,
    String? medicationNameAr,
  }) async {
    if (hiveMode == HiveInitResult.lockedBackgroundMode) {
      await _ttsService.speakArabic(
        'حان موعد الدواء في تطبيق سَنَد، يرجى فتح قفل الهاتف لتأكيد الجرعة.',
      );
      return;
    }
    if (!await _areMedRemindersEnabled()) return;
    final ok = await _audioCoordinator.acquireForTtsOrMedicationAlarm();
    if (ok) {
      try {
        await _alarmPlayer.setAsset('assets/audio/medication_alarm_ar.wav');
        await _alarmPlayer.play();
      } catch (_) {}
      await _audioCoordinator.releaseSession(
        expectedMode: SanadAudioMode.ttsOrAlarmPlayback,
      );
    }
    await _ttsService.speakArabic(
      'تذكير من سَنَد: حان الآن موعد تناول ${medicationNameAr ?? "جرعة الدواء المجدولة"}.',
    );
  }
}
