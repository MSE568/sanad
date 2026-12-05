abstract final class HiveBoxNames {
  static const String userProfile = 'sanad_user_profile_box';
  static const String medications = 'sanad_medications_box';
  static const String doseSchedules = 'sanad_dose_schedules_box';
  static const String doseLogs = 'sanad_dose_logs_box';
  static const String vitals = 'sanad_vitals_box';
  static const String doctorNotes = 'sanad_doctor_notes_box';
  static const String careCircle = 'sanad_care_circle_box';
  static const String chatMessages = 'sanad_chat_messages_box';
  static const String dailyRoutine = 'sanad_daily_routine_box';
  static const String offlineSyncQueue = 'sanad_offline_sync_queue_box';
  static const String doctorPortalCache = 'sanad_doctor_portal_cache_box';
  static const String deadLetters = 'sanad_dead_letters_box';
  static const String localStore = 'sanad_local_store_box';
}

abstract final class HiveTypeIds {
  static const int userProfile = 0;
  static const int medication = 1;
  static const int doseSchedule = 2;
  static const int doseLog = 3;
  static const int vitalReading = 4;
  static const int doctorNote = 5;
  static const int careMember = 6;
  static const int chatMessage = 7;
  static const int dailyRoutineHabit = 8;
  static const int offlineSyncAction = 9;
  static const int doctorPortalCache = 10;
  static const int deadLetterSync = 11;
}
