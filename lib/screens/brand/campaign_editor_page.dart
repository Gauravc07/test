import 'package:flutter/material.dart';

import '../../backend/marketplace_service.dart';
import '../../config/pricing.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../utils/format.dart';
import '../../utils/responsive.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/choice_toggle.dart';
import '../../widgets/marketplace_widgets.dart';

/// Brand side: write or edit a campaign brief. Pops with the saved
/// [Campaign].
class CampaignEditorPage extends StatefulWidget {
  const CampaignEditorPage({super.key, this.campaign, this.service});

  /// Null for a new campaign.
  final Campaign? campaign;
  final MarketplaceService? service;

  @override
  State<CampaignEditorPage> createState() => _CampaignEditorPageState();
}

class _CampaignEditorPageState extends State<CampaignEditorPage> {
  MarketplaceService get _service => widget.service ?? marketplaceService;

  final _formKey = GlobalKey<FormState>();
  late final CampaignDraft _d = widget.campaign == null
      ? CampaignDraft()
      : CampaignDraft.fromCampaign(widget.campaign!);

  late final _title = TextEditingController(text: _d.title);
  late final _description = TextEditingController(text: _d.description);
  late final _guidelines = TextEditingController(text: _d.guidelines);
  late final _landing = TextEditingController(text: _d.landingUrl);
  late final _product = TextEditingController(text: _d.productDetails);
  late final _payout = TextEditingController(
    text: _d.payoutPerCreator?.round().toString() ?? '',
  );
  late final _budget = TextEditingController(
    text: widget.campaign == null ? '' : _d.budget?.round().toString() ?? '',
  );
  late final _slots = TextEditingController(
    text: _d.creatorSlots?.toString() ?? '',
  );
  late final _minFollowers = TextEditingController(
    text: _d.minFollowers == 0 ? '' : _d.minFollowers.toString(),
  );
  late final _cities = TextEditingController(text: _d.cities.join(', '));
  late final _commission = TextEditingController(
    text: _d.commissionRate == null
        ? ''
        : formatPercent(_d.commissionRate!).replaceAll('%', ''),
  );
  late final _holdDays = TextEditingController(
    text: _d.commissionHoldDays.toString(),
  );

  bool get _hasCommission => (num.tryParse(_commission.text.trim()) ?? 0) > 0;

  late final _venue = TextEditingController(text: _d.eventVenue);
  late final _address = TextEditingController(text: _d.eventAddress);
  late final _eventCity = TextEditingController(text: _d.eventCity);
  late final _eventNotes = TextEditingController(text: _d.eventNotes);

  bool get _offline => _d.format == CampaignFormat.offline;

  String? _required(String? v, String what) =>
      _offline && (v ?? '').trim().isEmpty ? 'Enter the $what' : null;

  Future<void> _editQuestion([int? index]) async {
    final q = await showDialog<ApplicationQuestion>(
      context: context,
      builder: (_) => QuestionDialog(
        initial: index == null ? null : _d.questions[index],
        takenIds: {
          for (var i = 0; i < _d.questions.length; i++)
            if (i != index) _d.questions[i].id,
        },
      ),
    );
    if (q == null) return;
    setState(() {
      if (index == null) {
        _d.questions.add(q);
      } else {
        _d.questions[index] = q;
      }
    });
  }

  void _moveQuestion(int from, int to) => setState(() {
    final q = _d.questions.removeAt(from);
    _d.questions.insert(to, q);
  });

  bool _busy = false;
  String? _error;

  bool get _isNew => widget.campaign == null;
  bool get _isDraft =>
      _isNew || widget.campaign!.status == CampaignStatus.draft;

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _guidelines,
      _landing,
      _product,
      _payout,
      _budget,
      _slots,
      _minFollowers,
      _cities,
      _commission,
      _holdDays,
      _venue,
      _address,
      _eventCity,
      _eventNotes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save({required bool publish}) async {
    if (_busy) return;
    setState(() => _error = null);
    final valid = _formKey.currentState?.validate() ?? false;
    final hasDeliverables = _d.deliverables.values.any((n) => n > 0);
    final datesOk =
        _d.startDate == null ||
        _d.endDate == null ||
        !_d.endDate!.isBefore(_d.startDate!);
    if (!hasDeliverables) {
      setState(() => _error = 'Add at least one thing for creators to post.');
      return;
    }
    if (!datesOk) {
      setState(() => _error = 'The end date must be after the start date.');
      return;
    }
    if (_offline && _d.eventStartsAt == null) {
      setState(() => _error = 'Choose when the event starts.');
      return;
    }
    if (_offline &&
        _d.eventEndsAt != null &&
        _d.eventStartsAt != null &&
        !_d.eventEndsAt!.isAfter(_d.eventStartsAt!)) {
      setState(() => _error = 'The event must end after it starts.');
      return;
    }
    if (!valid) {
      setState(() => _error = 'Check the highlighted fields.');
      return;
    }

    _d
      ..title = _title.text
      ..description = _description.text
      ..guidelines = _guidelines.text
      ..landingUrl = _landing.text
      ..productDetails = _product.text
      ..payoutPerCreator = num.tryParse(_payout.text.trim())
      ..commissionRate = num.tryParse(_commission.text.trim())
      ..commissionHoldDays = int.tryParse(_holdDays.text.trim()) ?? 14
      ..eventVenue = _venue.text
      ..eventAddress = _address.text
      ..eventCity = _eventCity.text
      ..eventNotes = _eventNotes.text
      ..budget = num.tryParse(_budget.text.trim())
      ..creatorSlots = int.tryParse(_slots.text.trim())
      ..minFollowers = int.tryParse(_minFollowers.text.trim()) ?? 0
      ..cities = [
        for (final c in _cities.text.split(','))
          if (c.trim().isNotEmpty) c.trim(),
      ];

    setState(() => _busy = true);
    try {
      final saved = await _service.saveCampaign(
        _d,
        id: widget.campaign?.id,
        status: publish
            ? CampaignStatus.active
            : (_isNew ? CampaignStatus.draft : null),
      );
      if (!mounted) return;
      showToast(
        context,
        publish
            ? 'Campaign published.'
            : (_isNew ? 'Draft saved.' : 'Changes saved.'),
      );
      Navigator.of(context).pop(saved);
    } on MarketplaceFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _optionalNumber(String? v, {int? min, int? max, bool whole = false}) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return null;
    final n = whole ? int.tryParse(value) : num.tryParse(value);
    if (n == null) return whole ? 'Enter a whole number' : 'Enter a number';
    if (min != null && n < min) return 'Must be at least $min';
    if (max != null && n > max) return 'Must be at most $max';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final barter = _d.compensation == CompensationType.barter;
    final product = _d.compensation != CompensationType.paid;
    final twoUp = context.isSm;
    Widget pair(Widget a, Widget b) => twoUp
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          )
        : Column(children: [a, const SizedBox(height: 14), b]);

    return ShorPage(
      title: _isNew ? 'New campaign' : 'Edit campaign',
      bottomBar: BottomActions(
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _error!,
                style: AppText.sans(size: 14, color: const Color(0xFF9B1C1C)),
              ),
            ),
          if (_isDraft) ...[
            OutlineActionButton(
              label: 'Save draft',
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              onPressed: () => _save(publish: false),
            ),
            SolidButton(
              label: _busy ? 'Saving…' : 'Publish',
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              onPressed: () => _save(publish: true),
            ),
          ] else
            SolidButton(
              label: _busy ? 'Saving…' : 'Save changes',
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              onPressed: () => _save(publish: false),
            ),
        ],
      ),
      // A plain scroll view (not a lazy list) so every field validates.
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _section('The basics', [
                    TextFormField(
                      controller: _title,
                      maxLength: 200,
                      decoration: const InputDecoration(
                        labelText: 'Campaign name',
                        hintText: 'e.g. Monsoon skincare reels',
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? 'Give the campaign a name'
                          : null,
                    ),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: _description,
                      minLines: 3,
                      maxLines: 8,
                      maxLength: 5000,
                      decoration: const InputDecoration(
                        labelText: 'What is the campaign about?',
                        hintText:
                            'The product, the story you want told, and the audience',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 4),
                    pair(
                      DropdownButtonFormField<CampaignObjective>(
                        initialValue: _d.objective,
                        decoration: const InputDecoration(labelText: 'Goal'),
                        items: [
                          for (final o in CampaignObjective.values)
                            DropdownMenuItem(value: o, child: Text(o.label)),
                        ],
                        onChanged: (v) =>
                            setState(() => _d.objective = v ?? _d.objective),
                      ),
                      DropdownButtonFormField<String?>(
                        initialValue: _d.niche,
                        decoration: const InputDecoration(labelText: 'Niche'),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Any niche'),
                          ),
                          for (final n in niches)
                            DropdownMenuItem<String?>(value: n, child: Text(n)),
                        ],
                        onChanged: (v) => setState(() => _d.niche = v),
                      ),
                    ),
                  ]),
                  _section('Where it happens', [
                    ChoiceToggle<CampaignFormat>(
                      key: const ValueKey('campaign-format'),
                      options: {
                        for (final f in CampaignFormat.values) f: f.label,
                      },
                      selected: _d.format,
                      onChanged: (v) => setState(() => _d.format = v),
                    ),
                    const SizedBox(height: 12),
                    if (!_offline)
                      const Note(
                        'Creators make and post content from wherever they are.',
                      )
                    else ...[
                      const Note(
                        'An in-person event: a launch, store visit, workshop or '
                        'meetup. Invited and accepted creators see the address.',
                        icon: Icons.event_available_outlined,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const ValueKey('event-venue'),
                        controller: _venue,
                        maxLength: 160,
                        decoration: const InputDecoration(
                          labelText: 'Venue name',
                          hintText: 'e.g. The Studio, Koregaon Park',
                        ),
                        validator: (v) => _required(v, 'venue'),
                      ),
                      TextFormField(
                        key: const ValueKey('event-address'),
                        controller: _address,
                        maxLength: 400,
                        decoration: const InputDecoration(
                          labelText: 'Address (optional)',
                        ),
                      ),
                      TextFormField(
                        key: const ValueKey('event-city'),
                        controller: _eventCity,
                        maxLength: 80,
                        decoration: const InputDecoration(labelText: 'City'),
                        validator: (v) => _required(v, 'city'),
                      ),
                      const SizedBox(height: 4),
                      pair(
                        DateTimeField(
                          key: const ValueKey('event-starts'),
                          label: 'Starts',
                          value: _d.eventStartsAt,
                          onChanged: (d) =>
                              setState(() => _d.eventStartsAt = d),
                        ),
                        DateTimeField(
                          key: const ValueKey('event-ends'),
                          label: 'Ends (optional)',
                          value: _d.eventEndsAt,
                          onChanged: (d) => setState(() => _d.eventEndsAt = d),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _eventNotes,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                          labelText: 'Notes for guests (optional)',
                          hintText:
                              'Dress code, what to bring, parking, plus-ones…',
                          alignLabelWithHint: true,
                        ),
                      ),
                    ],
                  ]),
                  _section('What creators will post on Instagram', [
                    for (final e in deliverableTypes.entries)
                      _Counter(
                        label: e.value.$2,
                        value: _d.deliverables[e.key] ?? 0,
                        onChanged: (n) =>
                            setState(() => _d.deliverables[e.key] = n),
                      ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _guidelines,
                      minLines: 3,
                      maxLines: 8,
                      maxLength: 5000,
                      decoration: const InputDecoration(
                        labelText: 'Guidelines',
                        hintText:
                            'Must-haves, things to avoid, hashtags, accounts to tag, '
                            'links, the #ad disclosure…',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('landing-url'),
                      controller: _landing,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Landing page (optional)',
                        hintText: 'https://yourstore.com/products/serum',
                        helperText:
                            'Each creator gets a tracked link to this page, so you '
                            'see clicks and sales per creator.',
                        helperMaxLines: 2,
                      ),
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (t.isEmpty) return null;
                        final u = Uri.tryParse(t);
                        return u != null &&
                                u.scheme == 'https' &&
                                u.host.contains('.')
                            ? null
                            : 'Enter a full https:// link';
                      },
                    ),
                  ]),
                  _section('What you offer', [
                    ChoiceToggle<CompensationType>(
                      options: {
                        for (final t in CompensationType.values) t: t.label,
                      },
                      selected: _d.compensation,
                      onChanged: (v) => setState(() => _d.compensation = v),
                    ),
                    const SizedBox(height: 16),
                    if (!barter) ...[
                      TextFormField(
                        controller: _payout,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Payment per creator (₹)',
                          helperText: _d.acceptsQuotes
                              ? 'Optional when creators can quote their price'
                              : null,
                        ),
                        validator: (v) {
                          final value = (v ?? '').trim();
                          if (value.isEmpty) {
                            return _d.acceptsQuotes || _hasCommission
                                ? null
                                : 'Enter the payment, let creators quote, or pay commission';
                          }
                          return _optionalNumber(value, min: 0);
                        },
                      ),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _payout,
                        builder: (context, value, _) {
                          final amount = num.tryParse(value.text.trim());
                          return Note(campaignCostNote(amount));
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Let creators quote their own price'),
                        subtitle: const Text(
                          'They can propose a different amount when they apply.',
                        ),
                        value: _d.acceptsQuotes,
                        onChanged: (v) => setState(() => _d.acceptsQuotes = v),
                      ),
                    ],
                    if (barter) const Note(barterFeeNote),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: const ValueKey('commission-rate'),
                            controller: _commission,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Sales commission (%)',
                              hintText: 'e.g. 10',
                              helperText:
                                  'Optional. Paid on each order a creator drives',
                              helperMaxLines: 2,
                            ),
                            validator: (v) {
                              final t = (v ?? '').trim();
                              if (t.isEmpty) return null;
                              final n = num.tryParse(t);
                              return n == null || n <= 0 || n > 50
                                  ? 'Between 0.1 and 50'
                                  : null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            key: const ValueKey('commission-hold'),
                            controller: _holdDays,
                            enabled: _hasCommission,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Return window (days)',
                              helperText: 'Orders count after this many days',
                              helperMaxLines: 2,
                            ),
                            validator: (v) {
                              if (!_hasCommission) return null;
                              final n = int.tryParse((v ?? '').trim());
                              return n == null || n < 0 || n > 60
                                  ? '0 to 60 days'
                                  : null;
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_hasCommission)
                      const Note(
                        'Commission is worked out from orders on your connected '
                        'store that used the creator’s link or code. Add a landing '
                        'page above and connect your store in Account.',
                      ),
                    if (product) ...[
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _product,
                        minLines: 2,
                        maxLines: 5,
                        maxLength: 2000,
                        decoration: const InputDecoration(
                          labelText: 'Product details',
                          hintText:
                              'What creators receive, its value, and how it is delivered',
                          alignLabelWithHint: true,
                        ),
                        validator: (v) => (v ?? '').trim().isEmpty
                            ? 'Describe the product creators receive'
                            : null,
                      ),
                    ],
                  ]),
                  _section('Who can take part', [
                    ChoiceToggle<CampaignVisibility>(
                      options: const {
                        CampaignVisibility.open: 'Open to applications',
                        CampaignVisibility.inviteOnly: 'Invite only',
                      },
                      selected: _d.visibility,
                      onChanged: (v) => setState(() => _d.visibility = v),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _d.visibility == CampaignVisibility.open
                          ? 'Creators can find this campaign and apply. You can also invite creators.'
                          : 'Only creators you invite can see this campaign.',
                      style: AppText.sans(
                        size: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    pair(
                      TextFormField(
                        controller: _slots,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Creators needed',
                          helperText: 'Leave empty for no limit',
                        ),
                        validator: (v) =>
                            _optionalNumber(v, min: 1, max: 1000, whole: true),
                      ),
                      TextFormField(
                        controller: _minFollowers,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Minimum followers',
                          helperText: 'Shown to creators as a guide',
                        ),
                        validator: (v) =>
                            _optionalNumber(v, min: 0, whole: true),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _cities,
                      decoration: const InputDecoration(
                        labelText: 'Cities (optional)',
                        hintText: 'e.g. Mumbai, Pune',
                        helperText:
                            'For local campaigns. Separate with commas.',
                      ),
                    ),
                    const SizedBox(height: 14),
                    _DateField(
                      label: 'Apply by',
                      value: _d.applicationDeadline,
                      onChanged: (d) =>
                          setState(() => _d.applicationDeadline = d),
                    ),
                  ]),
                  _section('Application form', [
                    Text(
                      'Ask creators anything you need to shortlist them: their '
                      'city, past brand work, sizes for an outfit, a portfolio '
                      'link. Their answers show next to each application.',
                      style: AppText.sans(
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (var i = 0; i < _d.questions.length; i++)
                      QuestionTile(
                        question: _d.questions[i],
                        index: i,
                        onEdit: () => _editQuestion(i),
                        onRemove: () =>
                            setState(() => _d.questions.removeAt(i)),
                        onUp: i == 0 ? null : () => _moveQuestion(i, i - 1),
                        onDown: i == _d.questions.length - 1
                            ? null
                            : () => _moveQuestion(i, i + 1),
                      ),
                    if (_d.questions.length < ApplicationQuestion.maxQuestions)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const ValueKey('add-question'),
                          onPressed: () => _editQuestion(),
                          icon: const Icon(Icons.add),
                          label: Text(
                            _d.questions.isEmpty
                                ? 'Add a question'
                                : 'Add another question',
                          ),
                        ),
                      )
                    else
                      const Note('That’s the maximum of 10 questions.'),
                  ]),
                  _section('Timeline and budget', [
                    pair(
                      _DateField(
                        label: 'Campaign starts',
                        value: _d.startDate,
                        onChanged: (d) => setState(() => _d.startDate = d),
                      ),
                      _DateField(
                        label: 'Campaign ends',
                        value: _d.endDate,
                        onChanged: (d) => setState(() => _d.endDate = d),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _budget,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Total budget (₹, optional)',
                        helperText:
                            'Private to you. Defaults to payment × creators needed.',
                      ),
                      validator: (v) => _optionalNumber(v, min: 0),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [SectionTitle(title), ...children],
      ),
    ),
  );
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: AppText.sans(size: 15))),
        IconButton(
          tooltip: 'Fewer $label',
          onPressed: value > 0 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: AppText.sans(size: 16, weight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'More $label',
          onPressed: value < 20 ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(6),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: value == null
              ? const Icon(Icons.event_outlined)
              : IconButton(
                  tooltip: 'Clear $label',
                  icon: const Icon(Icons.close),
                  onPressed: () => onChanged(null),
                ),
        ),
        child: Text(
          value == null ? 'Not set' : formatDate(value),
          style: AppText.sans(
            size: 15,
            color: value == null ? AppColors.textMuted : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// What one creator costs the brand, for the payout preview.
String campaignCostNote(num? amount) {
  if (amount == null || amount <= 0) {
    return 'Brands pay the creator’s fee plus '
        '${Pricing.percent(Pricing.brandFeeRate)} Shor Protection and GST on '
        'that fee. No other charges.';
  }
  final q = DealQuote.of(amount);
  return 'Each creator costs you ${formatMoney(q.brandPays)} in total: '
      '${formatMoney(q.amount)} to the creator + ${formatMoney(q.brandFee)} '
      'Shor Protection + ${formatMoney(q.brandFeeGst)} GST.';
}

const barterFeeNote = Pricing.barterFeeWaived
    ? 'Barter campaigns are free during early access. Later they cost a flat '
          '₹${Pricing.barterCampaignFee} per campaign.'
    : 'Barter campaigns cost a flat ₹${Pricing.barterCampaignFee} per campaign.';

/// Picks a date, then a time.
class DateTimeField extends StatelessWidget {
  const DateTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final start = value ?? DateTime(now.year, now.month, now.day + 7, 18);
    final date = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
    );
    if (time == null) return;
    onChanged(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(6),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: value == null
              ? const Icon(Icons.schedule)
              : IconButton(
                  tooltip: 'Clear $label',
                  icon: const Icon(Icons.close),
                  onPressed: () => onChanged(null),
                ),
        ),
        child: Text(
          value == null ? 'Not set' : formatDateTime(value!),
          style: AppText.sans(
            size: 15,
            color: value == null ? AppColors.textMuted : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// One question in the brand's application form.
class QuestionTile extends StatelessWidget {
  const QuestionTile({
    super.key,
    required this.question,
    required this.index,
    required this.onEdit,
    required this.onRemove,
    this.onUp,
    this.onDown,
  });

  final ApplicationQuestion question;
  final int index;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  @override
  Widget build(BuildContext context) {
    final q = question;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${index + 1}. ${q.label}${q.required ? ' *' : ''}',
                  style: AppText.sans(size: 15, weight: FontWeight.w600),
                ),
                Text(
                  [
                    q.type.label,
                    if (q.type.hasOptions) q.options.join(' / '),
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sans(size: 13, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Move up',
            onPressed: onUp,
            icon: const Icon(Icons.arrow_upward, size: 18),
          ),
          IconButton(
            tooltip: 'Move down',
            onPressed: onDown,
            icon: const Icon(Icons.arrow_downward, size: 18),
          ),
          IconButton(
            tooltip: 'Edit question',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            tooltip: 'Remove question',
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
        ],
      ),
    );
  }
}

/// Adds or edits one application question.
class QuestionDialog extends StatefulWidget {
  const QuestionDialog({super.key, this.initial, this.takenIds = const {}});

  final ApplicationQuestion? initial;
  final Set<String> takenIds;

  @override
  State<QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<QuestionDialog> {
  late final _label = TextEditingController(text: widget.initial?.label);
  late final _options = TextEditingController(
    text: widget.initial?.options.join('\n'),
  );
  late QuestionType _type = widget.initial?.type ?? QuestionType.shortText;
  late bool _required = widget.initial?.required ?? true;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _options.dispose();
    super.dispose();
  }

  String _newId() {
    var n = widget.takenIds.length + 1;
    while (widget.takenIds.contains('q$n')) {
      n++;
    }
    return 'q$n';
  }

  void _save() {
    final q = ApplicationQuestion(
      id: widget.initial?.id ?? _newId(),
      label: _label.text.trim(),
      type: _type,
      required: _required,
      options: _type.hasOptions
          ? [
              for (final o in _options.text.split('\n'))
                if (o.trim().isNotEmpty) o.trim(),
            ]
          : const [],
    );
    final problem = q.problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.of(context).pop(q);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Add a question' : 'Edit question'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('question-label'),
                controller: _label,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Question',
                  hintText: 'e.g. Link to your best brand reel',
                ),
              ),
              DropdownButtonFormField<QuestionType>(
                key: const ValueKey('question-type'),
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Answer type'),
                items: [
                  for (final t in QuestionType.values)
                    DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (t) => setState(() => _type = t ?? _type),
              ),
              if (_type.hasOptions) ...[
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('question-options'),
                  controller: _options,
                  minLines: 3,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Choices, one per line',
                    hintText: 'Veg\nNon-veg\nVegan',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
              SwitchListTile(
                key: const ValueKey('question-required'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Required'),
                value: _required,
                onChanged: (v) => setState(() => _required = v),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: AppText.sans(size: 14, color: const Color(0xFF9B1C1C)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('question-save'),
          onPressed: _save,
          child: const Text('Save question'),
        ),
      ],
    );
  }
}
