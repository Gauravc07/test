import 'dart:async';

import 'package:flutter/material.dart';

import '../../backend/marketplace_service.dart';
import '../../backend/services_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../utils/format.dart';
import '../../widgets/marketplace_widgets.dart';
import '../../widgets/safety.dart';

/// Opens a direct chat with [userId], creating the thread if needed.
Future<void> openDirectChat(
  BuildContext context, {
  required String userId,
  required String name,
  ServicesService? services,
  MarketplaceService? marketplace,
}) async {
  final s = services ?? servicesService;
  try {
    final thread = await s.openThread(userId);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DmChatPage(
          threadId: thread,
          otherId: userId,
          otherName: name,
          services: s,
          marketplace: marketplace,
        ),
      ),
    );
  } on MarketplaceFailure catch (e) {
    if (context.mounted) showToast(context, e.message);
  }
}

/// A direct conversation between any two members.
class DmChatPage extends StatefulWidget {
  const DmChatPage({
    super.key,
    required this.threadId,
    required this.otherId,
    required this.otherName,
    this.services,
    this.marketplace,
  });

  final String threadId;
  final String otherId;
  final String otherName;
  final ServicesService? services;

  /// For reporting and blocking.
  final MarketplaceService? marketplace;

  @override
  State<DmChatPage> createState() => _DmChatPageState();
}

class _DmChatPageState extends State<DmChatPage> {
  ServicesService get _s => widget.services ?? servicesService;
  MarketplaceService get _m => widget.marketplace ?? marketplaceService;

  late final Stream<List<DmMessage>> _stream = _s.messages(widget.threadId);
  final _input = TextEditingController();
  bool _sending = false;
  int _seenUnread = 0;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _s.send(widget.threadId, text);
      _input.clear();
    } on MarketplaceFailure catch (e) {
      if (mounted) showToast(context, e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _markReadIfNeeded(List<DmMessage> messages, String? me) {
    final unread = messages
        .where((m) => m.senderId != me && m.readAt == null)
        .length;
    if (unread > 0 && unread != _seenUnread) {
      _seenUnread = unread;
      unawaited(_s.markRead(widget.threadId).catchError((Object _) {}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = _s.currentUserId;
    final name = widget.otherName;
    return ShorPage(
      title: name,
      actions: [
        PopupMenuButton<String>(
          tooltip: 'More',
          onSelected: (action) async {
            if (action == 'report') {
              await showReportSheet(
                context,
                service: _m,
                target: ReportTarget.user,
                targetId: widget.otherId,
                subject: name,
              );
            } else if (action == 'block') {
              final blocked = await confirmBlock(
                context,
                service: _m,
                userId: widget.otherId,
                name: name,
              );
              if (blocked && context.mounted) Navigator.of(context).pop();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'report', child: Text('Report $name')),
            PopupMenuItem(value: 'block', child: Text('Block $name')),
          ],
        ),
      ],
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<DmMessage>>(
              stream: _stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const ErrorPanel(
                    message: 'Could not load messages. Check your connection.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final messages = snapshot.data!;
                _markReadIfNeeded(messages, me);
                if (messages.isEmpty) {
                  return EmptyState(
                    icon: Icons.waving_hand_outlined,
                    title: 'Say hello to $name',
                    message:
                        'Introduce yourself and what you need: the work, your '
                        'timeline and budget. Keep payments and contracts '
                        'clear in writing.',
                  );
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[messages.length - 1 - i];
                    final mine = m.senderId == me;
                    return _DmBubble(
                      message: m,
                      mine: mine,
                      onLongPress: mine
                          ? null
                          : () => showReportSheet(
                              context,
                              service: _m,
                              target: ReportTarget.directMessage,
                              targetId: m.id,
                              subject: 'this message',
                            ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: AppColors.bgCard,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('dm-input'),
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 4000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Write a message',
                          counterText: '',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Send',
                      onPressed: _sending ? null : _send,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.navy,
                      ),
                      icon: const Icon(
                        Icons.send,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DmBubble extends StatelessWidget {
  const _DmBubble({
    required this.message,
    required this.mine,
    this.onLongPress,
  });

  final DmMessage message;
  final bool mine;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final bubble = Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mine ? AppColors.navy : AppColors.bgCard,
            borderRadius: BorderRadius.circular(16),
            border: mine ? null : Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message.body,
                style: AppText.sans(
                  size: 15,
                  height: 1.4,
                  color: mine ? Colors.white : AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                timeAgo(message.createdAt),
                style: AppText.sans(
                  size: 11,
                  color: mine ? Colors.white70 : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (onLongPress == null) return bubble;
    return Semantics(
      onLongPressHint: 'Report message',
      child: GestureDetector(onLongPress: onLongPress, child: bubble),
    );
  }
}
