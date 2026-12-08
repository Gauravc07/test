import 'package:flutter/material.dart';

import '../../backend/marketplace_service.dart';
import '../../config/app_config.dart';
import '../../widgets/reviews.dart';
import '../../widgets/safety.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../utils/format.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/marketplace_widgets.dart';
import '../collaboration_page.dart';
import 'discover_campaigns_tab.dart' show CampaignFacts;

/// Creator side: a campaign brief, with Apply or the existing collaboration.
class CampaignDetailPage extends StatelessWidget {
  const CampaignDetailPage({super.key, required this.campaignId, this.service});

  final String campaignId;
  final MarketplaceService? service;

  MarketplaceService get _service => service ?? marketplaceService;

  Future<(Campaign, Collaboration?, CreatorProfileData)> _load() async {
    final campaign = await _service.campaign(campaignId);
    final mine = await _service.myCollaborationFor(campaignId);
    final profile = await _service.myCreatorProfile();
    return (campaign, mine, profile);
  }

  @override
  Widget build(BuildContext context) {
    return ShorPage(
      title: 'Campaign',
      body: AsyncView<(Campaign, Collaboration?, CreatorProfileData)>(
        refresh: marketplaceRevision,
        load: _load,
        builder: (context, data, reload) {
          final (campaign, mine, profile) = data;
          return Column(
            children: [
              Expanded(
                child: PageList(
                  maxWidth: 820,
                  children: [
                    ...CampaignBrief.sections(
                      campaign,
                      creatorProfile: profile,
                    ),
                    const SizedBox(height: 20),
                    ProfileReviews(
                      userId: campaign.brandId,
                      service: _service,
                      title:
                          'What creators say about ${campaign.brandDisplayName}',
                      emptyMessage:
                          'No reviews yet. Creators review brands after each '
                          'completed deal on Shor.',
                    ),
                    const SizedBox(height: 20),
                    SafetyLinks(
                      reportLabel: 'Report campaign',
                      onReport: () => showReportSheet(
                        context,
                        service: _service,
                        target: ReportTarget.campaign,
                        targetId: campaign.id,
                        subject: 'this campaign',
                      ),
                      blockLabel: 'Block ${campaign.brandDisplayName}',
                      onBlock: () async {
                        final blocked = await confirmBlock(
                          context,
                          service: _service,
                          userId: campaign.brandId,
                          name: campaign.brandDisplayName,
                        );
                        if (blocked && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
              ),
              BottomActions(
                children: _actions(context, campaign, mine, profile),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _actions(
    BuildContext context,
    Campaign campaign,
    Collaboration? mine,
    CreatorProfileData profile,
  ) {
    if (mine != null) {
      return [
        StatusChip(
          mine.status.label(brand: false),
          tone: collabTone(mine.status),
        ),
        SolidButton(
          label: 'View collaboration',
          showArrow: true,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  CollaborationPage(collaborationId: mine.id, service: service),
            ),
          ),
        ),
      ];
    }
    if (!campaign.acceptingApplications) {
      return [
        Text(
          'Applications are closed',
          style: AppText.sans(size: 14, color: AppColors.textSecondary),
        ),
      ];
    }
    return [
      SolidButton(
        label: 'Apply now',
        showArrow: true,
        onPressed: () async {
          final sent = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            backgroundColor: AppColors.bgCard,
            builder: (_) => ApplySheet(
              campaign: campaign,
              profile: profile,
              service: _service,
            ),
          );
          if (sent == true && context.mounted) {
            showToast(
              context,
              'Application sent to ${campaign.brandDisplayName}.',
            );
          }
        },
      ),
    ];
  }
}

/// The parts of a campaign brief, shared by the creator and brand views.
class CampaignBrief {
  CampaignBrief._();

  static List<Widget> sections(
    Campaign c, {
    CreatorProfileData? creatorProfile,
  }) {
    final profile = creatorProfile;
    final belowMinimum =
        profile != null &&
        c.minFollowers > 0 &&
        (profile.followers ?? 0) < c.minFollowers;
    return [
      Row(
        children: [
          Avatar(name: c.brandDisplayName, imageUrl: c.brandLogoUrl, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.brandDisplayName,
                  style: AppText.sans(size: 15, weight: FontWeight.w600),
                ),
                if (c.brandInstagramHandle != null)
                  Row(
                    key: const ValueKey('brand-instagram'),
                    children: [
                      const Icon(
                        Icons.verified,
                        size: 14,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '@${c.brandInstagramHandle}'
                          '${c.brandInstagramFollowers == null ? '' : ' · ${formatCompact(c.brandInstagramFollowers!)} followers'}',
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sans(
                            size: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (c.status != CampaignStatus.active)
            StatusChip(c.status.label, tone: campaignTone(c.status)),
        ],
      ),
      const SizedBox(height: 14),
      Text(c.title, style: AppText.heading(28)),
      const SizedBox(height: 8),
      Text(
        c.compensationLabel,
        style: AppText.sans(
          size: 18,
          weight: FontWeight.w700,
          color: AppColors.accent,
        ),
      ),
      Text(
        c.isBarter ? 'You receive the product' : 'Per creator',
        style: AppText.sans(size: 13, color: AppColors.textMuted),
      ),
      const SizedBox(height: 14),
      CampaignFacts(campaign: c),
      const SizedBox(height: 20),
      if (profile != null &&
          !profile.instagramVerified &&
          AppConfig.instagramEnabled) ...[
        const Note(
          'Connect your Instagram from the Insights tab so brands see verified '
          'follower and engagement numbers on your application.',
          icon: Icons.link,
        ),
        const SizedBox(height: 12),
      ],
      if (belowMinimum) ...[
        Note(
          'This campaign asks for ${formatCompact(c.minFollowers)}+ followers and '
          'you have ${formatCompact(profile.followers ?? 0)}. You can still apply.',
          icon: Icons.people_outline,
        ),
        const SizedBox(height: 12),
      ],
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('What to post'),
            if (c.isOffline) ...[
              InfoRow('Format', 'Offline event'),
              if (c.eventStartsAt != null)
                InfoRow(
                  'When',
                  c.eventEndsAt == null
                      ? formatDateTime(c.eventStartsAt!)
                      : '${formatDateTime(c.eventStartsAt!)} – '
                            '${formatDateTime(c.eventEndsAt!)}',
                ),
              InfoRow(
                'Where',
                [
                  if ((c.eventVenue ?? '').isNotEmpty) c.eventVenue!,
                  if ((c.eventAddress ?? '').isNotEmpty) c.eventAddress!,
                  if ((c.eventCity ?? '').isNotEmpty) c.eventCity!,
                ].join(', '),
              ),
              if ((c.eventNotes ?? '').isNotEmpty)
                InfoRow('Good to know', c.eventNotes!),
            ],
            InfoRow('Deliverables', deliverablesSummary(c.deliverables)),
            if (c.paysCommission)
              InfoRow(
                'Sales commission',
                '${formatPercent(c.commissionRate!)} of every order from your '
                    'link or code, after a ${c.commissionHoldDays}-day return window',
              ),
            InfoRow('Platform', 'Instagram'),
            InfoRow('Goal', c.objective.label),
            if (c.niche != null) InfoRow('Niche', c.niche!),
            if (c.startDate != null || c.endDate != null)
              InfoRow(
                'Campaign dates',
                '${formatDate(c.startDate)} – ${formatDate(c.endDate)}',
              ),
            if (c.applicationDeadline != null)
              InfoRow('Apply by', formatDate(c.applicationDeadline)),
            if (c.creatorSlots != null)
              InfoRow('Creators wanted', '${c.creatorSlots}'),
            if (c.cities.isNotEmpty) InfoRow('Cities', c.cities.join(', ')),
            if (c.minFollowers > 0)
              InfoRow('Followers', '${formatCompact(c.minFollowers)} or more'),
          ],
        ),
      ),
      if ((c.description ?? '').trim().isNotEmpty) ...[
        const SizedBox(height: 14),
        _textCard('About the campaign', c.description!),
      ],
      if ((c.guidelines ?? '').trim().isNotEmpty) ...[
        const SizedBox(height: 14),
        _textCard('Guidelines', c.guidelines!),
      ],
      if (c.includesProduct && (c.productDetails ?? '').trim().isNotEmpty) ...[
        const SizedBox(height: 14),
        _textCard('Product', c.productDetails!),
      ],
      const SizedBox(height: 14),
      const SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle('How it works'),
            _Step(
              1,
              'Apply with a short pitch',
              'Or accept if the brand invited you.',
            ),
            _Step(
              2,
              'Get accepted',
              'The brand confirms the deliverables and amount.',
            ),
            _Step(
              3,
              'Share a draft',
              'The brand approves it or asks for changes.',
            ),
            _Step(
              4,
              'Post on Instagram',
              'Then paste the link to your live post.',
            ),
            _Step(
              5,
              'Get paid',
              'Request payment once the brand approves the post.',
            ),
          ],
        ),
      ),
    ];
  }

  static Widget _textCard(String title, String body) => SectionCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(title),
        Text(body.trim(), style: AppText.sans(size: 15, height: 1.55)),
      ],
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.detail);

  final int number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.accentSoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: AppText.sans(
                size: 12,
                weight: FontWeight.w700,
                color: AppColors.accent,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.sans(size: 14, weight: FontWeight.w600),
                ),
                Text(
                  detail,
                  style: AppText.sans(size: 13, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet where a creator writes their pitch (and quote).
class ApplySheet extends StatefulWidget {
  const ApplySheet({
    super.key,
    required this.campaign,
    required this.profile,
    required this.service,
  });

  final Campaign campaign;
  final CreatorProfileData profile;
  final MarketplaceService service;

  @override
  State<ApplySheet> createState() => _ApplySheetState();
}

class _ApplySheetState extends State<ApplySheet> {
  final _formKey = GlobalKey<FormState>();
  final _pitch = TextEditingController();
  late final _quote = TextEditingController(
    text:
        (widget.campaign.payoutPerCreator ?? widget.profile.rateMin)
            ?.round()
            .toString() ??
        '',
  );
  bool _busy = false;
  String? _error;

  /// Answers to the brand's application form, by question ID.
  final Map<String, Object?> _answers = {};
  late final Map<String, TextEditingController> _text = {
    for (final q in widget.campaign.questions)
      if (!q.type.hasOptions && q.type != QuestionType.yesNo)
        q.id: TextEditingController(),
  };

  @override
  void dispose() {
    _pitch.dispose();
    _quote.dispose();
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Reads the typed answers into [_answers] (numbers as numbers).
  void _collectText() {
    for (final q in widget.campaign.questions) {
      final c = _text[q.id];
      if (c == null) continue;
      final t = c.text.trim();
      _answers[q.id] = q.type == QuestionType.number
          ? (t.isEmpty ? null : num.tryParse(t) ?? t)
          : t;
    }
  }

  Widget _question(ApplicationQuestion q) {
    final label = '${q.label}${q.required ? ' *' : ''}';
    final controller = _text[q.id];
    if (controller != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: TextFormField(
          key: ValueKey('answer-${q.id}'),
          controller: controller,
          enabled: !_busy,
          minLines: q.type == QuestionType.longText ? 3 : 1,
          maxLines: q.type == QuestionType.longText ? 6 : 1,
          maxLength: switch (q.type) {
            QuestionType.shortText => 200,
            QuestionType.longText => 2000,
            _ => null,
          },
          keyboardType: switch (q.type) {
            QuestionType.number => TextInputType.number,
            QuestionType.url => TextInputType.url,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(
            labelText: label,
            hintText: q.type == QuestionType.url ? 'https://' : null,
            alignLabelWithHint: true,
          ),
          validator: (v) {
            final t = (v ?? '').trim();
            final value = q.type == QuestionType.number && t.isNotEmpty
                ? (num.tryParse(t) ?? t)
                : t;
            return q.check(value);
          },
        ),
      );
    }
    final selected = _answers[q.id];
    final choices = q.type == QuestionType.yesNo
        ? {true: 'Yes', false: 'No'}
        : {for (final o in q.options) o: o};
    final problem = _showChoiceErrors ? q.check(selected) : null;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        key: ValueKey('answer-${q.id}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.sans(size: 14, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final e in choices.entries)
                q.type == QuestionType.multiChoice
                    ? FilterChip(
                        label: Text(e.value),
                        selected: selected is List && selected.contains(e.key),
                        onSelected: _busy
                            ? null
                            : (on) => setState(() {
                                final list = [
                                  if (selected is List) ...selected,
                                ];
                                on ? list.add(e.key) : list.remove(e.key);
                                _answers[q.id] = list;
                              }),
                      )
                    : ChoiceChip(
                        label: Text(e.value),
                        selected: selected == e.key,
                        onSelected: _busy
                            ? null
                            : (on) => setState(
                                () => _answers[q.id] = on ? e.key : null,
                              ),
                      ),
            ],
          ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                problem,
                style: AppText.sans(size: 12, color: const Color(0xFF9B1C1C)),
              ),
            ),
        ],
      ),
    );
  }

  bool _showChoiceErrors = false;

  Future<void> _send() async {
    if (_busy) return;
    _collectText();
    final formOk = _formKey.currentState?.validate() ?? false;
    final problem = checkAnswers(widget.campaign.questions, _answers);
    if (!formOk || problem != null) {
      setState(() => _showChoiceErrors = true);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.apply(
        widget.campaign.id,
        pitch: _pitch.text,
        quote: widget.campaign.canQuote
            ? num.tryParse(_quote.text.trim())
            : null,
        answers: {
          for (final e in _answers.entries)
            if (e.value != null) e.key: e.value,
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } on MarketplaceFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Apply to ${c.title}', style: AppText.heading(22)),
                  const SizedBox(height: 6),
                  Text(
                    'Tell ${c.brandDisplayName} why you are a good fit. Mention '
                    'your audience, content style and a past brand post if you have one.',
                    style: AppText.sans(
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _pitch,
                    minLines: 4,
                    maxLines: 8,
                    maxLength: 3000,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Your pitch',
                      alignLabelWithHint: true,
                    ),
                    validator: (v) => (v ?? '').trim().length < 20
                        ? 'Write at least a couple of sentences'
                        : null,
                  ),
                  if (c.canQuote) ...[
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _quote,
                      enabled: !_busy,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Your price (₹)',
                        helperText: c.payoutPerCreator == null
                            ? 'The brand asked creators to quote.'
                            : 'The brand offers ${formatMoney(c.payoutPerCreator)}. '
                                  'You can quote a different price.',
                      ),
                      validator: (v) {
                        final n = num.tryParse((v ?? '').trim());
                        return n == null || n <= 0 ? 'Enter your price' : null;
                      },
                    ),
                  ] else if (!c.isBarter) ...[
                    const SizedBox(height: 8),
                    Note('Fixed price: ${formatMoney(c.payoutPerCreator)}.'),
                  ],
                  if (c.questions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'QUESTIONS FROM ${c.brandDisplayName.toUpperCase()}',
                      style: AppText.label(),
                    ),
                    for (final q in c.questions) _question(q),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: AppText.sans(
                        size: 14,
                        color: const Color(0xFF9B1C1C),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SolidButton(
                    label: _busy ? 'Sending…' : 'Send application',
                    fullWidth: true,
                    onPressed: _send,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
