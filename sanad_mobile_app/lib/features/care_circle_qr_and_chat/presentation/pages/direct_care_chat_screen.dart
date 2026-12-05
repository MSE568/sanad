import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_dimensions.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/di/injection_container.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/services/location_gps_service.dart';
import '../bloc/healthcare_chat_bloc.dart';

/// Screen 31 — Direct Doctor / Caregiver / Pharmacy Chat (`رسائل الرعاية الصحية` — Figma Node `2001:3394`).
class DirectCareChatScreen extends StatefulWidget {
  final String roomId;

  const DirectCareChatScreen({
    super.key,
    this.roomId = '',
  });

  @override
  State<DirectCareChatScreen> createState() => _DirectCareChatScreenState();
}

class _DirectCareChatScreenState extends State<DirectCareChatScreen> {
  final _inputController = TextEditingController();

  static const List<String> _quickReplies = [
    'سؤال عن الجرعة',
    'تأكيد الموعد',
    'أنا بخير والحمد لله',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.roomId.isEmpty) return;
      context.read<HealthcareChatBloc>().add(ChatRoomOpened(widget.roomId));
    });
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty || widget.roomId.isEmpty) return;
    context
        .read<HealthcareChatBloc>()
        .add(ChatMessageSent(text, roomId: widget.roomId));
    _inputController.clear();
  }

  Future<void> _pickAndSendImage() async {
    if (widget.roomId.isEmpty) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      context.read<HealthcareChatBloc>().add(
            ChatMessageSent(
              'مرفق صورة طبية (${picked.name})',
              roomId: widget.roomId,
              messageType: 'IMAGE',
              attachmentFile: File(picked.path),
            ),
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('تعذر فتح معرض الصور على هذا الجهاز حالياً.'),
            backgroundColor: AppColors.emergencyCrimson,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: BlocConsumer<HealthcareChatBloc, HealthcareChatState>(
          listenWhen: (p, c) =>
              p.feedbackNonce != c.feedbackNonce && c.feedbackAr != null,
          listener: (context, state) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(state.feedbackAr!),
                  backgroundColor: AppColors.primaryBrandNavy,
                ),
              );
          },
          builder: (context, state) {
            final room = state.roomById(widget.roomId);
            final messages = state.messagesForRoom(widget.roomId);

            return Column(
              children: [
                // Chat Sub-Header dynamically bound to `roomId`
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.pageHorizontalMargin,
                    vertical: 10,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.cardSurfaceWhite,
                    border: Border(
                      bottom: BorderSide(color: AppColors.dividerHairline),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go(RouteNames.chatRooms),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room?.participantNameAr ?? 'محادثة الرعاية الصحية',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyEmphasizedLg,
                            ),
                            Text(
                              room != null
                                  ? '• ${room.roleBadgeAr} • متاح'
                                  : '• قناة تواصل مشفرة',
                              style: AppTypography.captionNavXs.copyWith(
                                color: AppColors.onGreenDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'اتصال صوتي',
                        onPressed: () async {
                          final phone = room?.phone.trim() ?? '';
                          if (phone.isNotEmpty &&
                              sl.isRegistered<
                                  LocationGpsAndEmergencyFallbackService>()) {
                            final dialed = await sl<
                                    LocationGpsAndEmergencyFallbackService>()
                                .dialPhoneNumber(phone);
                            if (!dialed && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'تعذر فتح تطبيق الاتصال لهذا الرقم.',
                                  ),
                                  backgroundColor: AppColors.emergencyCrimson,
                                ),
                              );
                            }
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('لا يتوفر رقم هاتف مباشر حالياً.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(
                          Icons.call_rounded,
                          color: AppColors.interactiveMedicalBlue,
                        ),
                      ),
                      InkWell(
                        borderRadius:
                            BorderRadius.circular(AppDimensions.radiusPill),
                        onTap: () => context.push(RouteNames.sosHub),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.emergencyCrimson,
                            borderRadius:
                                BorderRadius.circular(AppDimensions.radiusPill),
                          ),
                          child: Text(
                            'طوارئ SOS',
                            style: AppTypography.captionNavXs.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Room-Scoped Messages Stream
                Expanded(
                  child: messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'ابدأ المحادثة مع ${room?.participantNameAr ?? 'عضو الرعاية'} عبر الرسائل السريعة أو كتابة رسالتك.',
                              textAlign: TextAlign.center,
                              style: AppTypography.bodyDefaultMd,
                            ),
                          ),
                        )
                      : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    separatorBuilder: (_, index) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final msg = messages[index];
                      return Align(
                        alignment: msg.isOutgoing
                            ? AlignmentDirectional.centerStart
                            : AlignmentDirectional.centerEnd,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 310),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: msg.isOutgoing
                                  ? AppColors.secondaryDeepNavy
                                  : AppColors.cardSurfaceWhite,
                              borderRadius: BorderRadius.circular(16),
                              border: msg.isOutgoing
                                  ? null
                                  : Border.all(
                                      color: AppColors.dividerHairline,
                                    ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  msg.textAr,
                                  style: AppTypography.bodyDefaultMd.copyWith(
                                    color: msg.isOutgoing
                                        ? Colors.white
                                        : AppColors.textPrimaryInk,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  msg.timeAr,
                                  style: AppTypography.captionNavXs.copyWith(
                                    color: msg.isOutgoing
                                        ? AppColors.softBlueContainer
                                        : AppColors.textMutedCaption,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // 1-Tap Quick Replies
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      for (final chip in _quickReplies) ...[
                        ActionChip(
                          label: Text(chip, style: AppTypography.captionNavXs),
                          backgroundColor: AppColors.softBlueContainer,
                          onPressed: () => _send(chip),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),

                // Input Bar
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  decoration: const BoxDecoration(
                    color: AppColors.cardSurfaceWhite,
                    border: Border(
                      top: BorderSide(color: AppColors.dividerHairline),
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'إرفاق صورة',
                        onPressed: _pickAndSendImage,
                        icon: const Icon(
                          Icons.attach_file_rounded,
                          color: AppColors.interactiveMedicalBlue,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _inputController,
                          onSubmitted: _send,
                          decoration: const InputDecoration(
                            hintText: 'اكتب رسالتك هنا...',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primaryBrandNavy,
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: () => _send(_inputController.text),
                        icon:
                            const Icon(Icons.send_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
