import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/bloc/connectivity_bloc/connectivity_bloc.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/theme/sanad_motion.dart';
import '../../../../core/widgets/sanad_widgets.dart';
import '../../../health_record_and_vitals/presentation/bloc/health_vitals_bloc.dart';
import '../../../patient_home_and_medications/presentation/bloc/medications_bloc.dart';
import '../../../patient_home_and_medications/presentation/bloc/patient_dashboard_bloc.dart';
import '../bloc/voice_assistant_bloc.dart';

/// Dedicated Interactive Voice Assistant Screen connecting microphone capture (`record` / `speech_to_text`),
/// Google Colab Faster-Whisper + JointMARBERTv2 + Piper Arabic TTS, and offline emergency/dose commands.
class VoiceAssistantScreen extends StatefulWidget {
  const VoiceAssistantScreen({super.key});

  @override
  State<VoiceAssistantScreen> createState() => _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState extends State<VoiceAssistantScreen> {
  final TextEditingController _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _sendPrompt(BuildContext context, String text, bool isOffline) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final nextMedId =
        context.read<MedicationsBloc>().state.nextActionableDose?.id;
    context.read<VoiceAssistantBloc>().add(
          VoicePromptChipTapped(
            trimmed,
            isOfflineMode: isOffline,
            targetMedicationId: nextMedId,
          ),
        );
    _textController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final isOffline = !context.watch<ConnectivityBloc>().state.isOnline;

    return BlocListener<VoiceAssistantBloc, VoiceAssistantState>(
      listenWhen: (p, c) => p.actionNonce != c.actionNonce,
      listener: (context, state) {
        if (state.pendingNavigationRoute != null &&
            state.pendingNavigationRoute!.isNotEmpty) {
          context.push(state.pendingNavigationRoute!);
        }
        if (state.cloudActionAlreadyExecuted) {
          context
              .read<MedicationsBloc>()
              .add(const MedicationsHydrationRequested());
          context
              .read<PatientDashboardBloc>()
              .add(const DashboardHydrationRequested());
          context
              .read<HealthVitalsBloc>()
              .add(const HealthVitalsHydrationRequested());
          return;
        }
        if (state.pendingDoseConfirmMedId != null) {
          context
              .read<MedicationsBloc>()
              .add(MedicationDoseTaken(state.pendingDoseConfirmMedId!));
        }
        if (state.pendingDoseSnoozeMedId != null) {
          context
              .read<MedicationsBloc>()
              .add(MedicationDoseSnoozed(state.pendingDoseSnoozeMedId!));
        }
        if (state.pendingLoggedGlucoseMgDl != null) {
          final vState = context.read<HealthVitalsBloc>().state;
          context.read<HealthVitalsBloc>().add(
                VitalReadingAdded(
                  systolicBp: vState.hasReadings ? vState.latestSystolic : 120,
                  diastolicBp: vState.hasReadings ? vState.latestDiastolic : 80,
                  heartRateBpm:
                      vState.hasReadings ? vState.latestHeartRate : 72,
                  glucoseMgDl: state.pendingLoggedGlucoseMgDl,
                  sourceLabelAr: 'مساعد سَنَد الصوتي',
                  sourceTypeCode: 'VOICE_ASSISTANT',
                ),
              );
        }
        if (state.pendingLoggedSystolicBp != null &&
            state.pendingLoggedDiastolicBp != null) {
          final vState = context.read<HealthVitalsBloc>().state;
          context.read<HealthVitalsBloc>().add(
                VitalReadingAdded(
                  systolicBp: state.pendingLoggedSystolicBp!,
                  diastolicBp: state.pendingLoggedDiastolicBp!,
                  heartRateBpm:
                      vState.hasReadings ? vState.latestHeartRate : 72,
                  sourceLabelAr: 'مساعد سَنَد الصوتي',
                  sourceTypeCode: 'VOICE_ASSISTANT',
                ),
              );
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        appBar: AppBar(
          title: const Text('مساعد سَنَد الصوتي الذكي'),
          backgroundColor: AppColors.primaryBrandNavy,
          foregroundColor: Colors.white,
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: BlocBuilder<VoiceAssistantBloc, VoiceAssistantState>(
              builder: (context, state) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SanadStatusCard(
                        rightAccentColor: isOffline
                            ? AppColors.sanadWarmGold
                            : AppColors.clinicalStableGreen,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isOffline
                                  ? 'الوضع المحلي دون إنترنت (الأوامر الأساسية)'
                                  : 'متصل بمحرك سَنَد للذكاء الاصطناعي (Colab AI)',
                              style: AppTypography.titleSectionSm,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'اضغط على زر الميكروفون وتحدث بطبيعتك باللهجة المصرية لتسجيل جرعتك أو قياساتك أو السؤال عن أدويتك أو طلب الطوارئ.',
                              style: AppTypography.bodyDefaultMd,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: GestureDetector(
                          onTap: state.isProcessing
                              ? null
                              : () {
                                  final nextMedId = context
                                      .read<MedicationsBloc>()
                                      .state
                                      .nextActionableDose
                                      ?.id;
                                  context.read<VoiceAssistantBloc>().add(
                                        VoiceMicToggled(
                                          isOfflineMode: isOffline,
                                          targetMedicationId: nextMedId,
                                        ),
                                      );
                                },
                          child: SanadPulseRing(
                            active: state.isListening,
                            color: AppColors.emergencyCrimson,
                            size: 132,
                            maxScale: 1.30,
                            duration: SanadMotion.voiceListeningPulse,
                            child: AnimatedContainer(
                              duration: SanadMotion.durationOf(
                                context,
                                SanadMotion.stateChange,
                              ),
                              curve: SanadMotion.standardCurve,
                              width: 132,
                              height: 132,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: state.isListening
                                    ? AppColors.emergencyCrimson
                                    : AppColors.primaryBrandNavy,
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2800254E),
                                    blurRadius: 20,
                                    offset: Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    state.isListening
                                        ? Icons.stop_rounded
                                        : Icons.mic_rounded,
                                    color: Colors.white,
                                    size: 48,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    state.isProcessing
                                        ? 'جاري الفهم...'
                                        : (state.isListening
                                            ? 'إيقاف وإرسال'
                                            : 'اضغط للتحدث'),
                                    style: AppTypography.captionNavXs.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      AnimatedSwitcher(
                        duration: SanadMotion.durationOf(
                          context,
                          SanadMotion.stateChange,
                        ),
                        switchInCurve: SanadMotion.standardCurve,
                        switchOutCurve: SanadMotion.exitCurve,
                        child: (state.lastTranscriptAr != null &&
                                state.lastTranscriptAr!.isNotEmpty)
                            ? Column(
                                key: ValueKey(
                                  'transcript_${state.lastTranscriptAr}',
                                ),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SanadStatusCard(
                                    rightAccentColor:
                                        AppColors.interactiveMedicalBlue,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'ما فهمته منك:',
                                          style: AppTypography.captionNavXs,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          state.lastTranscriptAr!,
                                          style: AppTypography.bodyDefaultMd,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      AnimatedSwitcher(
                        duration: SanadMotion.durationOf(
                          context,
                          SanadMotion.stateChange,
                        ),
                        switchInCurve: SanadMotion.standardCurve,
                        switchOutCurve: SanadMotion.exitCurve,
                        child: (state.lastSpokenReplyAr != null &&
                                state.lastSpokenReplyAr!.isNotEmpty)
                            ? Column(
                                key: ValueKey(
                                  'reply_${state.lastSpokenReplyAr}',
                                ),
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SanadStatusCard(
                                    rightAccentColor:
                                        AppColors.clinicalStableGreen,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'رد سَنَد:',
                                          style: AppTypography.captionNavXs,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          state.lastSpokenReplyAr!,
                                          style: AppTypography.titleSectionSm,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                      Text('أوامر سريعة باللهجة المصرية:',
                          style: AppTypography.titleSectionSm),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final phrase in const [
                            'خدت الدواء',
                            'أجل التذكير',
                            'امتى ميعاد الدواء الجاي؟',
                            'سجل قياس الضغط 130 على 85',
                            'سجل السكر 120',
                            'افتح أدويتي',
                          ])
                            ActionChip(
                              label: Text(phrase),
                              onPressed: () =>
                                  _sendPrompt(context, phrase, isOffline),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              decoration: const InputDecoration(
                                hintText: 'أو اكتب طلبك هنا (مثال: سجل السكر 118)...',
                                border: OutlineInputBorder(),
                              ),
                              onSubmitted: (val) =>
                                  _sendPrompt(context, val, isOffline),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: () => _sendPrompt(
                              context,
                              _textController.text,
                              isOffline,
                            ),
                            icon: const Icon(Icons.send_rounded),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
