import 'dart:convert';
import 'package:hive_ce/hive.dart';
import '../hive_box_names.dart';

abstract class JsonBackedHiveAdapter<T> extends TypeAdapter<T> {
  @override
  final int typeId;

  JsonBackedHiveAdapter(this.typeId);

  Map<String, dynamic> toMap(T obj);
  T fromMap(Map<String, dynamic> map);

  @override
  T read(BinaryReader reader) {
    final jsonStr = reader.readString();
    return fromMap(jsonDecode(jsonStr) as Map<String, dynamic>);
  }

  @override
  void write(BinaryWriter writer, T obj) {
    writer.writeString(jsonEncode(toMap(obj)));
  }
}

// [typeId: 0] UserProfileHiveModel
class UserProfileHiveModel {
  final String id;
  final String publicSanadCode;
  final String role; // PATIENT | CAREGIVER | DOCTOR
  final String fullName;
  final String phoneNumber;
  final String? email;
  final int birthYear;
  final String gender;
  final String fontScalePreset;
  final bool onboardingCompleted;
  final String? bloodType;
  final String? addressAr;
  final List<String> chronicConditionsAr;
  final String? avatarUrl;
  final String verificationStatus;
  final String? specialtyAr;
  final String? hospitalNameAr;
  final String? emergencyContactName;
  final String? emergencyContactPhone;

  const UserProfileHiveModel({
    required this.id,
    required this.publicSanadCode,
    required this.role,
    required this.fullName,
    required this.phoneNumber,
    this.email,
    required this.birthYear,
    required this.gender,
    this.fontScalePreset = 'LARGE',
    this.onboardingCompleted = false,
    this.bloodType,
    this.addressAr,
    this.chronicConditionsAr = const [],
    this.avatarUrl,
    this.verificationStatus = 'APPROVED',
    this.specialtyAr,
    this.hospitalNameAr,
    this.emergencyContactName,
    this.emergencyContactPhone,
  });
}

class UserProfileHiveModelAdapter
    extends JsonBackedHiveAdapter<UserProfileHiveModel> {
  UserProfileHiveModelAdapter() : super(HiveTypeIds.userProfile);

  @override
  Map<String, dynamic> toMap(UserProfileHiveModel obj) => {
        'id': obj.id,
        'public_sanad_code': obj.publicSanadCode,
        'role': obj.role,
        'full_name': obj.fullName,
        'phone_number': obj.phoneNumber,
        'email': obj.email,
        'birth_year': obj.birthYear,
        'gender': obj.gender,
        'font_scale_preset': obj.fontScalePreset,
        'onboarding_completed': obj.onboardingCompleted,
        'blood_type': obj.bloodType,
        'address_ar': obj.addressAr,
        'chronic_conditions_ar': obj.chronicConditionsAr,
        'avatar_url': obj.avatarUrl,
        'verification_status': obj.verificationStatus,
        'specialty_ar': obj.specialtyAr,
        'hospital_name_ar': obj.hospitalNameAr,
        'emergency_contact_name': obj.emergencyContactName,
        'emergency_contact_phone': obj.emergencyContactPhone,
      };

  @override
  UserProfileHiveModel fromMap(Map<String, dynamic> map) => UserProfileHiveModel(
        id: map['id'] as String? ?? '',
        publicSanadCode: map['public_sanad_code'] as String? ?? '',
        role: map['role'] as String? ?? 'PATIENT',
        fullName: map['full_name'] as String? ?? '',
        phoneNumber: map['phone_number'] as String? ?? '',
        email: map['email'] as String?,
        birthYear: (map['birth_year'] as num?)?.toInt() ?? 0,
        gender: map['gender'] as String? ?? 'MALE',
        fontScalePreset: map['font_scale_preset'] as String? ?? 'LARGE',
        onboardingCompleted: map['onboarding_completed'] as bool? ?? false,
        bloodType: map['blood_type'] as String?,
        addressAr: map['address_ar'] as String?,
        chronicConditionsAr: List<String>.from(
          (map['chronic_conditions_ar'] as List?) ?? const [],
        ),
        avatarUrl: map['avatar_url'] as String?,
        verificationStatus:
            map['verification_status'] as String? ?? 'APPROVED',
        specialtyAr: map['specialty_ar'] as String?,
        hospitalNameAr: map['hospital_name_ar'] as String?,
        emergencyContactName: map['emergency_contact_name'] as String?,
        emergencyContactPhone: map['emergency_contact_phone'] as String?,
      );
}

// [typeId: 1] MedicationHiveModel
class MedicationHiveModel {
  final String id;
  final String tradeNameAr;
  final String? tradeNameEn;
  final String concentrationText;
  final String dosageForm;
  final int doseQuantityPerIntake;
  final String frequencyLabelAr;
  final String mealTiming;
  final int remainingStockUnits;
  final bool isChronicContinuous;
  final String status;
  final List<String> atcCodes;
  final String? activeIngredientsAr;
  final double? geriatricMaxDailyMg;
  final String? notesAr;

  const MedicationHiveModel({
    required this.id,
    required this.tradeNameAr,
    this.tradeNameEn,
    required this.concentrationText,
    this.dosageForm = 'TABLETS',
    this.doseQuantityPerIntake = 1,
    required this.frequencyLabelAr,
    this.mealTiming = 'AFTER_MEAL',
    this.remainingStockUnits = 30,
    this.isChronicContinuous = true,
    this.status = 'ACTIVE',
    this.atcCodes = const [],
    this.activeIngredientsAr,
    this.geriatricMaxDailyMg,
    this.notesAr,
  });
}

class MedicationHiveModelAdapter
    extends JsonBackedHiveAdapter<MedicationHiveModel> {
  MedicationHiveModelAdapter() : super(HiveTypeIds.medication);

  @override
  Map<String, dynamic> toMap(MedicationHiveModel obj) => {
        'id': obj.id,
        'trade_name_ar': obj.tradeNameAr,
        'trade_name_en': obj.tradeNameEn,
        'concentration_text': obj.concentrationText,
        'dosage_form': obj.dosageForm,
        'dose_quantity_per_intake': obj.doseQuantityPerIntake,
        'frequency_label_ar': obj.frequencyLabelAr,
        'meal_timing': obj.mealTiming,
        'remaining_stock_units': obj.remainingStockUnits,
        'is_chronic_continuous': obj.isChronicContinuous,
        'status': obj.status,
        'atc_codes': obj.atcCodes,
        'active_ingredients_ar': obj.activeIngredientsAr,
        'geriatric_max_daily_mg': obj.geriatricMaxDailyMg,
        'notes_ar': obj.notesAr,
      };

  @override
  MedicationHiveModel fromMap(Map<String, dynamic> map) => MedicationHiveModel(
        id: map['id']?.toString() ?? '',
        tradeNameAr: map['trade_name_ar']?.toString() ?? '',
        tradeNameEn: map['trade_name_en']?.toString(),
        concentrationText: map['concentration_text']?.toString() ?? '',
        dosageForm: map['dosage_form']?.toString() ?? 'TABLETS',
        doseQuantityPerIntake:
            (map['dose_quantity_per_intake'] as num?)?.toInt() ?? 1,
        frequencyLabelAr: map['frequency_label_ar']?.toString() ?? 'مرة يومياً',
        mealTiming: map['meal_timing']?.toString() ?? 'AFTER_MEAL',
        remainingStockUnits:
            (map['remaining_stock_units'] as num?)?.toInt() ?? 30,
        isChronicContinuous: map['is_chronic_continuous'] as bool? ?? true,
        status: map['status']?.toString() ?? 'ACTIVE',
        atcCodes: ((map['atc_codes'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        activeIngredientsAr: map['active_ingredients_ar']?.toString(),
        geriatricMaxDailyMg:
            (map['geriatric_max_daily_mg'] as num?)?.toDouble(),
        notesAr: map['notes_ar']?.toString(),
      );
}

// [typeId: 2] DoseScheduleHiveModel
class DoseScheduleHiveModel {
  final String id;
  final String medicationId;
  final String scheduledLocalTime;
  final String periodLabelAr;
  final bool isEnabled;

  const DoseScheduleHiveModel({
    required this.id,
    required this.medicationId,
    required this.scheduledLocalTime,
    required this.periodLabelAr,
    this.isEnabled = true,
  });
}

class DoseScheduleHiveModelAdapter
    extends JsonBackedHiveAdapter<DoseScheduleHiveModel> {
  DoseScheduleHiveModelAdapter() : super(HiveTypeIds.doseSchedule);

  @override
  Map<String, dynamic> toMap(DoseScheduleHiveModel obj) => {
        'id': obj.id,
        'medication_id': obj.medicationId,
        'scheduled_local_time': obj.scheduledLocalTime,
        'period_label_ar': obj.periodLabelAr,
        'is_enabled': obj.isEnabled,
      };

  @override
  DoseScheduleHiveModel fromMap(Map<String, dynamic> map) =>
      DoseScheduleHiveModel(
        id: map['id']?.toString() ?? '',
        medicationId: map['medication_id']?.toString() ?? '',
        scheduledLocalTime: map['scheduled_local_time']?.toString() ?? '08:00',
        periodLabelAr: map['period_label_ar']?.toString() ?? 'صباحاً',
        isEnabled: map['is_enabled'] as bool? ?? true,
      );
}

// [typeId: 3] DoseLogHiveModel
class DoseLogHiveModel {
  final String id;
  final String scheduleId;
  final String medicationId;
  final String status; // PENDING_CONFIRMATION | TAKEN | SNOOZED_15M | MISSED_ESCALATED | SKIPPED
  final String? takenAtIso;
  final String idempotencyKey;
  final String? scheduledDateLocal;

  const DoseLogHiveModel({
    required this.id,
    required this.scheduleId,
    required this.medicationId,
    required this.status,
    this.takenAtIso,
    required this.idempotencyKey,
    this.scheduledDateLocal,
  });
}

class DoseLogHiveModelAdapter extends JsonBackedHiveAdapter<DoseLogHiveModel> {
  DoseLogHiveModelAdapter() : super(HiveTypeIds.doseLog);

  @override
  Map<String, dynamic> toMap(DoseLogHiveModel obj) => {
        'id': obj.id,
        'schedule_id': obj.scheduleId,
        'medication_id': obj.medicationId,
        'status': obj.status,
        'taken_at_iso': obj.takenAtIso,
        'idempotency_key': obj.idempotencyKey,
        'scheduled_date_local': obj.scheduledDateLocal,
      };

  @override
  DoseLogHiveModel fromMap(Map<String, dynamic> map) => DoseLogHiveModel(
        id: map['id']?.toString() ?? '',
        scheduleId: map['schedule_id']?.toString() ?? '',
        medicationId: map['medication_id']?.toString() ?? '',
        status: map['status']?.toString() ?? 'PENDING_CONFIRMATION',
        takenAtIso: map['taken_at_iso']?.toString(),
        idempotencyKey: map['idempotency_key']?.toString() ?? '',
        scheduledDateLocal: map['scheduled_date_local']?.toString(),
      );
}

// [typeId: 4] VitalReadingHiveModel
class VitalReadingHiveModel {
  final String id;
  final String recordedAtIso;
  final int? systolicBp;
  final int? diastolicBp;
  final int? heartRateBpm;
  final int? spo2Percent;
  final double? temperatureCelsius;
  final int? glucoseMgDl;
  final String? glucoseContext;
  final String sourceType;

  const VitalReadingHiveModel({
    required this.id,
    required this.recordedAtIso,
    this.systolicBp,
    this.diastolicBp,
    this.heartRateBpm,
    this.spo2Percent,
    this.temperatureCelsius,
    this.glucoseMgDl,
    this.glucoseContext,
    this.sourceType = 'MANUAL_INPUT',
  });
}

class VitalReadingHiveModelAdapter
    extends JsonBackedHiveAdapter<VitalReadingHiveModel> {
  VitalReadingHiveModelAdapter() : super(HiveTypeIds.vitalReading);

  @override
  Map<String, dynamic> toMap(VitalReadingHiveModel obj) => {
        'id': obj.id,
        'recorded_at_iso': obj.recordedAtIso,
        'systolic_bp': obj.systolicBp,
        'diastolic_bp': obj.diastolicBp,
        'heart_rate_bpm': obj.heartRateBpm,
        'spo2_percent': obj.spo2Percent,
        'temperature_celsius': obj.temperatureCelsius,
        'glucose_mg_dl': obj.glucoseMgDl,
        'glucose_context': obj.glucoseContext,
        'source_type': obj.sourceType,
      };

  @override
  VitalReadingHiveModel fromMap(Map<String, dynamic> map) =>
      VitalReadingHiveModel(
        id: map['id']?.toString() ?? '',
        recordedAtIso: map['recorded_at_iso']?.toString() ?? '',
        systolicBp: (map['systolic_bp'] as num?)?.toInt(),
        diastolicBp: (map['diastolic_bp'] as num?)?.toInt(),
        heartRateBpm: (map['heart_rate_bpm'] as num?)?.toInt(),
        spo2Percent: (map['spo2_percent'] as num?)?.toInt(),
        temperatureCelsius: (map['temperature_celsius'] as num?)?.toDouble(),
        glucoseMgDl: (map['glucose_mg_dl'] as num?)?.toInt(),
        glucoseContext: map['glucose_context']?.toString(),
        sourceType: map['source_type']?.toString() ?? 'MANUAL_INPUT',
      );
}

// [typeId: 5] DoctorNoteHiveModel
class DoctorNoteHiveModel {
  final String id;
  final String authorNameAr;
  final String noteTextAr;
  final String createdAtIso;

  const DoctorNoteHiveModel({
    required this.id,
    required this.authorNameAr,
    required this.noteTextAr,
    required this.createdAtIso,
  });
}

class DoctorNoteHiveModelAdapter
    extends JsonBackedHiveAdapter<DoctorNoteHiveModel> {
  DoctorNoteHiveModelAdapter() : super(HiveTypeIds.doctorNote);

  @override
  Map<String, dynamic> toMap(DoctorNoteHiveModel obj) => {
        'id': obj.id,
        'author_name_ar': obj.authorNameAr,
        'note_text_ar': obj.noteTextAr,
        'created_at_iso': obj.createdAtIso,
      };

  @override
  DoctorNoteHiveModel fromMap(Map<String, dynamic> map) => DoctorNoteHiveModel(
        id: map['id']?.toString() ?? '',
        authorNameAr: map['author_name_ar']?.toString() ?? '',
        noteTextAr: map['note_text_ar']?.toString() ?? '',
        createdAtIso: map['created_at_iso']?.toString() ?? '',
      );
}

// [typeId: 6] CareMemberHiveModel
class CareMemberHiveModel {
  final String id;
  final String publicCode;
  final String fullNameAr;
  final String role;
  final String subtitleAr;
  final String phone;
  final bool canReceiveMedAlerts;
  final bool canViewDailyVitals;
  final bool canReceiveSosAlerts;
  final bool canEditMedSchedule;

  const CareMemberHiveModel({
    required this.id,
    required this.publicCode,
    required this.fullNameAr,
    required this.role,
    required this.subtitleAr,
    this.phone = '',
    this.canReceiveMedAlerts = true,
    this.canViewDailyVitals = true,
    this.canReceiveSosAlerts = true,
    this.canEditMedSchedule = false,
  });
}

class CareMemberHiveModelAdapter
    extends JsonBackedHiveAdapter<CareMemberHiveModel> {
  CareMemberHiveModelAdapter() : super(HiveTypeIds.careMember);

  @override
  Map<String, dynamic> toMap(CareMemberHiveModel obj) => {
        'id': obj.id,
        'public_code': obj.publicCode,
        'full_name_ar': obj.fullNameAr,
        'role': obj.role,
        'subtitle_ar': obj.subtitleAr,
        'phone_e164': obj.phone,
        'can_receive_med_alerts': obj.canReceiveMedAlerts,
        'can_view_daily_vitals': obj.canViewDailyVitals,
        'can_receive_sos_alerts': obj.canReceiveSosAlerts,
        'can_edit_med_schedule': obj.canEditMedSchedule,
      };

  @override
  CareMemberHiveModel fromMap(Map<String, dynamic> map) => CareMemberHiveModel(
        id: map['id']?.toString() ?? '',
        publicCode: map['public_code']?.toString() ?? '',
        fullNameAr: map['full_name_ar']?.toString() ?? '',
        role: map['role']?.toString() ?? 'CAREGIVER',
        subtitleAr: map['subtitle_ar']?.toString() ?? '',
        phone: map['phone_e164']?.toString() ?? '',
        canReceiveMedAlerts: map['can_receive_med_alerts'] as bool? ?? true,
        canViewDailyVitals: map['can_view_daily_vitals'] as bool? ?? true,
        canReceiveSosAlerts: map['can_receive_sos_alerts'] as bool? ?? true,
        canEditMedSchedule: map['can_edit_med_schedule'] as bool? ?? false,
      );
}

// [typeId: 7] ChatMessageHiveModel
class ChatMessageHiveModel {
  final String id;
  final String roomId;
  final String senderId;
  final String contentText;
  final String createdAtIso;
  final bool isOutgoing;

  const ChatMessageHiveModel({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.contentText,
    required this.createdAtIso,
    required this.isOutgoing,
  });
}

class ChatMessageHiveModelAdapter
    extends JsonBackedHiveAdapter<ChatMessageHiveModel> {
  ChatMessageHiveModelAdapter() : super(HiveTypeIds.chatMessage);

  @override
  Map<String, dynamic> toMap(ChatMessageHiveModel obj) => {
        'id': obj.id,
        'room_id': obj.roomId,
        'sender_id': obj.senderId,
        'content_text': obj.contentText,
        'created_at_iso': obj.createdAtIso,
        'is_outgoing': obj.isOutgoing,
      };

  @override
  ChatMessageHiveModel fromMap(Map<String, dynamic> map) =>
      ChatMessageHiveModel(
        id: map['id']?.toString() ?? '',
        roomId: map['room_id']?.toString() ?? '',
        senderId: map['sender_id']?.toString() ?? '',
        contentText: map['content_text']?.toString() ?? '',
        createdAtIso: map['created_at_iso']?.toString() ?? '',
        isOutgoing: map['is_outgoing'] as bool? ?? false,
      );
}

// [typeId: 8] DailyRoutineHabitHiveModel
class DailyRoutineHabitHiveModel {
  final String routineDateLocal;
  final bool waterCompleted;
  final bool movementCompleted;
  final bool restCompleted;

  const DailyRoutineHabitHiveModel({
    required this.routineDateLocal,
    this.waterCompleted = false,
    this.movementCompleted = false,
    this.restCompleted = false,
  });
}

class DailyRoutineHabitHiveModelAdapter
    extends JsonBackedHiveAdapter<DailyRoutineHabitHiveModel> {
  DailyRoutineHabitHiveModelAdapter() : super(HiveTypeIds.dailyRoutineHabit);

  @override
  Map<String, dynamic> toMap(DailyRoutineHabitHiveModel obj) => {
        'routine_date_local': obj.routineDateLocal,
        'water_completed': obj.waterCompleted,
        'movement_completed': obj.movementCompleted,
        'rest_completed': obj.restCompleted,
      };

  @override
  DailyRoutineHabitHiveModel fromMap(Map<String, dynamic> map) =>
      DailyRoutineHabitHiveModel(
        routineDateLocal: map['routine_date_local']?.toString() ?? '',
        waterCompleted: map['water_completed'] as bool? ?? false,
        movementCompleted: map['movement_completed'] as bool? ?? false,
        restCompleted: map['rest_completed'] as bool? ?? false,
      );
}

// [typeId: 9] OfflineSyncActionHiveModel
class OfflineSyncActionHiveModel {
  final String actionId; // UUIDv7
  final String? dependsOnActionId;
  final String idempotencyKey;
  final String entityType;
  final String operation;
  final Map<String, dynamic> payloadJson;
  final String clientTimestampIso;

  const OfflineSyncActionHiveModel({
    required this.actionId,
    this.dependsOnActionId,
    required this.idempotencyKey,
    required this.entityType,
    required this.operation,
    required this.payloadJson,
    required this.clientTimestampIso,
  });
}

class OfflineSyncActionHiveModelAdapter
    extends JsonBackedHiveAdapter<OfflineSyncActionHiveModel> {
  OfflineSyncActionHiveModelAdapter() : super(HiveTypeIds.offlineSyncAction);

  @override
  Map<String, dynamic> toMap(OfflineSyncActionHiveModel obj) => {
        'action_id': obj.actionId,
        'depends_on_action_id': obj.dependsOnActionId,
        'idempotency_key': obj.idempotencyKey,
        'entity_type': obj.entityType,
        'operation': obj.operation,
        'payload_json': obj.payloadJson,
        'client_timestamp_iso': obj.clientTimestampIso,
      };

  @override
  OfflineSyncActionHiveModel fromMap(Map<String, dynamic> map) =>
      OfflineSyncActionHiveModel(
        actionId: map['action_id']?.toString() ?? '',
        dependsOnActionId: map['depends_on_action_id']?.toString(),
        idempotencyKey: map['idempotency_key']?.toString() ?? '',
        entityType: map['entity_type']?.toString() ?? '',
        operation: map['operation']?.toString() ?? '',
        payloadJson:
            Map<String, dynamic>.from(map['payload_json'] as Map? ?? const {}),
        clientTimestampIso: map['client_timestamp_iso']?.toString() ?? '',
      );
}

// [typeId: 10] DoctorPortalCacheHiveModel
class DoctorPortalCacheHiveModel {
  final String cacheKey;
  final Map<String, dynamic> snapshotJson;
  final String updatedAtIso;

  const DoctorPortalCacheHiveModel({
    required this.cacheKey,
    required this.snapshotJson,
    required this.updatedAtIso,
  });
}

class DoctorPortalCacheHiveModelAdapter
    extends JsonBackedHiveAdapter<DoctorPortalCacheHiveModel> {
  DoctorPortalCacheHiveModelAdapter() : super(HiveTypeIds.doctorPortalCache);

  @override
  Map<String, dynamic> toMap(DoctorPortalCacheHiveModel obj) => {
        'cache_key': obj.cacheKey,
        'snapshot_json': obj.snapshotJson,
        'updated_at_iso': obj.updatedAtIso,
      };

  @override
  DoctorPortalCacheHiveModel fromMap(Map<String, dynamic> map) =>
      DoctorPortalCacheHiveModel(
        cacheKey: map['cache_key']?.toString() ?? '',
        snapshotJson:
            Map<String, dynamic>.from(map['snapshot_json'] as Map? ?? const {}),
        updatedAtIso: map['updated_at_iso']?.toString() ?? '',
      );
}

// [typeId: 11] DeadLetterSyncHiveModel
class DeadLetterSyncHiveModel {
  final String actionId;
  final String? deadLetterId;
  final String entityType;
  final String operation;
  final String reasonCode;
  final String reasonAr;
  final Map<String, dynamic> payloadJson;
  final String quarantinedAtIso;

  const DeadLetterSyncHiveModel({
    required this.actionId,
    this.deadLetterId,
    required this.entityType,
    required this.operation,
    required this.reasonCode,
    required this.reasonAr,
    required this.payloadJson,
    required this.quarantinedAtIso,
  });
}

class DeadLetterSyncHiveModelAdapter
    extends JsonBackedHiveAdapter<DeadLetterSyncHiveModel> {
  DeadLetterSyncHiveModelAdapter() : super(HiveTypeIds.deadLetterSync);

  @override
  Map<String, dynamic> toMap(DeadLetterSyncHiveModel obj) => {
        'action_id': obj.actionId,
        'dead_letter_id': obj.deadLetterId,
        'entity_type': obj.entityType,
        'operation': obj.operation,
        'reason_code': obj.reasonCode,
        'reason_ar': obj.reasonAr,
        'payload_json': obj.payloadJson,
        'quarantined_at_iso': obj.quarantinedAtIso,
      };

  @override
  DeadLetterSyncHiveModel fromMap(Map<String, dynamic> map) =>
      DeadLetterSyncHiveModel(
        actionId: map['action_id'] as String? ?? '',
        deadLetterId: map['dead_letter_id'] as String?,
        entityType: map['entity_type'] as String? ?? '',
        operation: map['operation'] as String? ?? '',
        reasonCode: map['reason_code'] as String? ?? 'REJECTED',
        reasonAr: map['reason_ar'] as String? ?? 'تعذر مزامنة العملية مع الخادم',
        payloadJson:
            Map<String, dynamic>.from(map['payload_json'] as Map? ?? const {}),
        quarantinedAtIso: map['quarantined_at_iso'] as String? ?? '',
      );
}
