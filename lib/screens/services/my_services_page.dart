import 'package:flutter/material.dart';

import '../../backend/marketplace_service.dart';
import '../../backend/services_service.dart';
import '../../theme/app_text.dart';
import '../../widgets/app_buttons.dart';
import '../../widgets/marketplace_widgets.dart';
import 'find_services_tab.dart';

/// "Offer your services": a page for creators and brands; professionals
/// see the same editor on their profile tab.
class MyServicesPage extends StatelessWidget {
  const MyServicesPage({super.key, this.services});

  final ServicesService? services;

  @override
  Widget build(BuildContext context) {
    return ShorPage(
      title: 'Your services',
      body: PageList(
        maxWidth: 820,
        children: [MyServicesEditor(services: services)],
      ),
    );
  }
}

/// Edits the signed-in member's service profile and packages.
class MyServicesEditor extends StatefulWidget {
  const MyServicesEditor({super.key, this.services});

  final ServicesService? services;

  @override
  State<MyServicesEditor> createState() => _MyServicesEditorState();
}

class _MyServicesEditorState extends State<MyServicesEditor> {
  ServicesService get _s => widget.services ?? servicesService;

  ServiceProfile? _p;
  String? _loadError;
  bool _busy = false;
  String? _error;

  final _headline = TextEditingController();
  final _bio = TextEditingController();
  final _experience = TextEditingController();
  final _cities = TextEditingController();
  final _languages = TextEditingController();
  final _rate = TextEditingController();
  final _links = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await _s.myProfile();
      if (!mounted) return;
      _headline.text = p.headline;
      _bio.text = p.bio;
      _experience.text = p.experienceYears?.toString() ?? '';
      _cities.text = p.cities.join(', ');
      _languages.text = p.languages.join(', ');
      _rate.text = p.rateFrom?.round().toString() ?? '';
      _links.text = p.portfolioLinks.join('\n');
      setState(() => _p = p);
    } on MarketplaceFailure catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _headline,
      _bio,
      _experience,
      _cities,
      _languages,
      _rate,
      _links,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _list(String text, {String sep = ','}) => [
    for (final x in text.split(sep))
      if (x.trim().isNotEmpty) x.trim(),
  ];

  Future<void> _save() async {
    final p = _p;
    if (p == null || _busy) return;
    p
      ..headline = _headline.text.trim()
      ..bio = _bio.text.trim()
      ..experienceYears = int.tryParse(_experience.text.trim())
      ..cities = _list(_cities.text)
      ..languages = _list(_languages.text)
      ..rateFrom = num.tryParse(_rate.text.trim())
      ..portfolioLinks = _list(_links.text, sep: '\n');
    final problem = p.problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _s.saveMyProfile(p);
      if (mounted) {
        showToast(
          context,
          p.listed
              ? 'Saved. Your profile shows in Find services.'
              : 'Saved. Turn on "Show me in Find services" when you’re ready.',
        );
      }
    } on MarketplaceFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPackage([ServicePackage? k]) async {
    final p = _p;
    if (p == null) return;
    final saved = await showDialog<ServicePackage>(
      context: context,
      builder: (_) =>
          PackageDialog(initial: k, position: k?.position ?? p.packages.length),
    );
    if (saved == null) return;
    try {
      final stored = await _s.savePackage(saved);
      setState(() {
        final i = p.packages.indexWhere((x) => x.id == stored.id);
        i < 0 ? p.packages.add(stored) : p.packages[i] = stored;
      });
    } on MarketplaceFailure catch (e) {
      if (mounted) showToast(context, e.message);
    }
  }

  Future<void> _deletePackage(ServicePackage k) async {
    final ok = await confirmAction(
      context,
      title: 'Delete "${k.title}"?',
      message: 'It disappears from your profile straight away.',
      confirmLabel: 'Delete package',
    );
    if (!ok || k.id == null) return;
    try {
      await _s.deletePackage(k.id!);
      setState(() => _p!.packages.removeWhere((x) => x.id == k.id));
    } on MarketplaceFailure catch (e) {
      if (mounted) showToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null) return ErrorPanel(message: _loadError!);
    final p = _p;
    if (p == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Your service profile'),
              SwitchListTile(
                key: const ValueKey('service-listed'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Show me in Find services'),
                subtitle: Text(
                  p.listed
                      ? 'Creators and brands can find and message you.'
                      : p.listingProblem ??
                            'Hidden. Turn on when your profile is ready.',
                ),
                value: p.listed,
                onChanged: (v) => setState(() => p.listed = v),
              ),
              const SizedBox(height: 8),
              Text('WHAT YOU DO (UP TO 5)', style: AppText.label()),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final pr in Profession.values)
                    FilterChip(
                      label: Text(pr.label),
                      selected: p.professions.contains(pr),
                      onSelected: (on) => setState(() {
                        if (on && p.professions.length < 5) {
                          p.professions.add(pr);
                        } else {
                          p.professions.remove(pr);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('service-headline'),
                controller: _headline,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Headline',
                  hintText: 'e.g. Reels editor for beauty and food creators',
                ),
              ),
              TextField(
                controller: _bio,
                minLines: 3,
                maxLines: 8,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'About you',
                  hintText:
                      'Who you’ve worked with, your style, how you work, what '
                      'clients can expect.',
                  alignLabelWithHint: true,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _experience,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Years of experience',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _rate,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Rates from (₹, optional)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _cities,
                decoration: const InputDecoration(
                  labelText: 'Cities you work in',
                  hintText: 'Pune, Mumbai',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _languages,
                decoration: const InputDecoration(
                  labelText: 'Languages',
                  hintText: 'Hindi, English, Marathi',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _links,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Portfolio links (one per line, up to 6)',
                  hintText:
                      'https://drive.google.com/...\nhttps://behance.net/...',
                  alignLabelWithHint: true,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available for new work'),
                value: p.available,
                onChanged: (v) => setState(() => p.available = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('I work remotely too'),
                value: p.remoteOk,
                onChanged: (v) => setState(() => p.remoteOk = v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: AppText.sans(size: 14, color: const Color(0xFF9B1C1C)),
                ),
              ],
              const SizedBox(height: 12),
              SolidButton(
                key: const ValueKey('service-save'),
                label: _busy ? 'Saving…' : 'Save profile',
                fullWidth: true,
                onPressed: _save,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionTitle(
          'Packages',
          trailing: p.packages.length < 6
              ? SmallButton(
                  key: const ValueKey('add-package'),
                  label: 'Add package',
                  onPressed: () => _editPackage(),
                )
              : null,
        ),
        if (p.packages.isEmpty)
          const Note(
            'Packages make you easy to hire: e.g. "Reel edit, ₹1,500 per '
            'video, 2 revisions, delivered in 2 days". Add up to 6.',
          )
        else
          for (final k in p.packages) ...[
            PackageCard(
              package: k,
              trailing: PopupMenuButton<String>(
                tooltip: 'Package options',
                onSelected: (a) =>
                    a == 'edit' ? _editPackage(k) : _deletePackage(k),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// Adds or edits a service package.
class PackageDialog extends StatefulWidget {
  const PackageDialog({super.key, this.initial, this.position = 0});

  final ServicePackage? initial;
  final int position;

  @override
  State<PackageDialog> createState() => _PackageDialogState();
}

class _PackageDialogState extends State<PackageDialog> {
  late final _title = TextEditingController(text: widget.initial?.title);
  late final _description = TextEditingController(
    text: widget.initial?.description,
  );
  late final _deliverables = TextEditingController(
    text: widget.initial?.deliverables.join('\n'),
  );
  late final _price = TextEditingController(
    text: widget.initial?.price?.round().toString(),
  );
  late final _days = TextEditingController(
    text: widget.initial?.deliveryDays?.toString(),
  );
  late PriceUnit _unit = widget.initial?.unit ?? PriceUnit.fixed;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _description, _deliverables, _price, _days]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final priceText = _price.text.trim();
    final daysText = _days.text.trim();
    if (priceText.isNotEmpty && num.tryParse(priceText) == null) {
      setState(
        () => _error = 'Enter the price as a number, or leave it empty.',
      );
      return;
    }
    if (daysText.isNotEmpty && int.tryParse(daysText) == null) {
      setState(() => _error = 'Enter delivery time in whole days.');
      return;
    }
    final k = ServicePackage(
      id: widget.initial?.id,
      title: _title.text.trim(),
      description: _description.text.trim(),
      deliverables: [
        for (final d in _deliverables.text.split('\n'))
          if (d.trim().isNotEmpty) d.trim(),
      ],
      price: num.tryParse(priceText),
      unit: _unit,
      deliveryDays: int.tryParse(daysText),
      position: widget.position,
    );
    final problem = k.problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    Navigator.of(context).pop(k);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Add a package' : 'Edit package'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('package-title'),
                controller: _title,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Package name',
                  hintText: 'e.g. Reel edit',
                ),
              ),
              TextField(
                controller: _description,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              TextField(
                key: const ValueKey('package-deliverables'),
                controller: _deliverables,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'What’s included, one per line',
                  hintText: '1 reel up to 60s\n2 revisions\nCaptions and music',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('package-price'),
                      controller: _price,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Price (₹)',
                        helperText: 'Empty: on request',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<PriceUnit>(
                      initialValue: _unit,
                      decoration: const InputDecoration(labelText: 'Charged'),
                      items: [
                        for (final u in PriceUnit.values)
                          DropdownMenuItem(value: u, child: Text(u.label)),
                      ],
                      onChanged: (u) => setState(() => _unit = u ?? _unit),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _days,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Delivery time in days (optional)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: AppText.sans(size: 14, color: const Color(0xFF9B1C1C)),
                ),
              ],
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
          key: const ValueKey('package-save'),
          onPressed: _save,
          child: const Text('Save package'),
        ),
      ],
    );
  }
}
