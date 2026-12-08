import 'package:flutter/material.dart';

import '../../backend/marketplace_service.dart';
import '../../backend/services_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_text.dart';
import '../../utils/format.dart';
import '../../utils/links.dart';
import '../../utils/responsive.dart';
import '../../widgets/marketplace_widgets.dart';
import '../../widgets/responsive_grid.dart';
import '../../widgets/safety.dart';
import 'dm_chat_page.dart';

/// Search managers, editors, photographers, models and other
/// professionals, for creators and brands alike.
class FindServicesTab extends StatefulWidget {
  const FindServicesTab({super.key, this.services, this.marketplace});

  final ServicesService? services;
  final MarketplaceService? marketplace;

  @override
  State<FindServicesTab> createState() => _FindServicesTabState();
}

class _FindServicesTabState extends State<FindServicesTab> {
  ServicesService get _s => widget.services ?? servicesService;
  ServiceFilter _filter = const ServiceFilter();
  final _search = TextEditingController();
  final _city = TextEditingController();
  int _version = 0;

  @override
  void dispose() {
    _search.dispose();
    _city.dispose();
    super.dispose();
  }

  void _apply(ServiceFilter f) => setState(() {
    _filter = f;
    _version++;
  });

  void _applyText() =>
      _apply(_filter.copyWith(query: _search.text, city: _city.text));

  Future<(List<ServiceProfile>, Set<String>)> _load() async =>
      (await _s.search(_filter), await _s.savedIds());

  @override
  Widget build(BuildContext context) {
    return PageList(
      onRefresh: () async => setState(() => _version++),
      children: [
        const TabHeader(
          title: 'Find services',
          subtitle:
              'Managers, editors, photographers, models and more, for creators '
              'and brands. Compare experience, packages and prices, then message.',
        ),
        TextField(
          key: const ValueKey('services-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _applyText(),
          decoration: pillInputDecoration(
            hint: 'Search by name or what they do',
            icon: Icons.search,
            suffix: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: RoundIconButton(
                icon: Icons.arrow_forward,
                tooltip: 'Search',
                dark: true,
                size: 42,
                onPressed: _applyText,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilterRow(
          children: [
            FilterDropdown<Profession?>(
              key: const ValueKey('profession-filter'),
              label: 'Profession',
              value: _filter.profession,
              items: {
                null: 'All professions',
                for (final p in Profession.values) p: p.label,
              },
              onChanged: (v) => _apply(_filter.copyWith(profession: () => v)),
            ),
            SizedBox(
              width: 170,
              height: 42,
              child: TextField(
                controller: _city,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _applyText(),
                decoration: pillInputDecoration(
                  hint: 'City',
                  icon: Icons.place_outlined,
                ),
              ),
            ),
            FilterChip(
              label: const Text('Available now'),
              selected: _filter.availableOnly,
              onSelected: (v) => _apply(_filter.copyWith(availableOnly: v)),
            ),
            FilterChip(
              key: const ValueKey('saved-filter'),
              label: const Text('Saved'),
              selected: _filter.savedOnly,
              onSelected: (v) => _apply(_filter.copyWith(savedOnly: v)),
            ),
          ],
        ),
        const SizedBox(height: 18),
        AsyncView<(List<ServiceProfile>, Set<String>)>(
          key: ValueKey(_version),
          refresh: marketplaceRevision,
          load: _load,
          builder: (context, data, reload) {
            final (people, saved) = data;
            if (people.isEmpty) {
              return EmptyState(
                icon: Icons.person_search_outlined,
                title: _filter.savedOnly
                    ? 'Nobody saved yet'
                    : 'No professionals match',
                message: _filter.savedOnly
                    ? 'Tap the bookmark on a profile to save it here.'
                    : 'Try another profession or city, or clear the search.',
              );
            }
            return ResponsiveGrid(
              columns: context.responsive<int>(1, md: 2, xl: 3),
              spacing: 14,
              children: [
                for (final p in people)
                  ServiceCard(
                    profile: p,
                    saved: saved.contains(p.id),
                    onOpen: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ServiceProfilePage(
                          id: p.id,
                          services: widget.services,
                          marketplace: widget.marketplace,
                        ),
                      ),
                    ),
                    onToggleSave: () async {
                      try {
                        await _s.setSaved(p.id, !saved.contains(p.id));
                      } on MarketplaceFailure catch (e) {
                        if (context.mounted) showToast(context, e.message);
                      }
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class ServiceCard extends StatelessWidget {
  const ServiceCard({
    super.key,
    required this.profile,
    required this.saved,
    required this.onOpen,
    required this.onToggleSave,
  });

  final ServiceProfile profile;
  final bool saved;
  final VoidCallback onOpen;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return SectionCard(
      key: ValueKey('service-${p.id}'),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(name: p.name, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            p.name,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.sans(
                              size: 16,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (p.instagramVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified,
                            size: 16,
                            color: AppColors.accent,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      p.professionsLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sans(
                        size: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: saved ? 'Remove from saved' : 'Save',
                onPressed: onToggleSave,
                icon: Icon(
                  saved ? Icons.bookmark : Icons.bookmark_border,
                  color: saved ? AppColors.accent : AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            p.headline,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.sans(size: 14, height: 1.45),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (p.startingPrice != null) TagPill(p.startingPrice!),
              if (p.experienceYears != null)
                TagPill(
                  '${p.experienceYears} yr${p.experienceYears == 1 ? '' : 's'} experience',
                ),
              if (p.cities.isNotEmpty)
                TagPill(
                  p.cities.take(2).join(', '),
                  icon: Icons.place_outlined,
                ),
              if (p.ratingCount > 0)
                TagPill(
                  '★ ${p.ratingAverage!.toStringAsFixed(1)} (${p.ratingCount})',
                ),
              if (!p.available) const TagPill('Busy'),
            ],
          ),
        ],
      ),
    );
  }
}

/// One professional's full profile: about, packages, portfolio, and ways to
/// get in touch.
class ServiceProfilePage extends StatelessWidget {
  const ServiceProfilePage({
    super.key,
    required this.id,
    this.services,
    this.marketplace,
  });

  final String id;
  final ServicesService? services;
  final MarketplaceService? marketplace;

  ServicesService get _s => services ?? servicesService;

  @override
  Widget build(BuildContext context) {
    return ShorPage(
      title: 'Profile',
      body: AsyncView<(ServiceProfile, Set<String>)>(
        refresh: marketplaceRevision,
        load: () async => (await _s.profile(id), await _s.savedIds()),
        builder: (context, data, reload) {
          final (p, saved) = data;
          final isMe = p.id == _s.currentUserId;
          final isSaved = saved.contains(p.id);
          return PageList(
            maxWidth: 820,
            children: [
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Avatar(name: p.name, size: 64),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name, style: AppText.heading(24)),
                              Text(
                                p.professionsLabel,
                                style: AppText.sans(
                                  size: 14,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              if (p.instagramVerified &&
                                  p.instagramHandle != null)
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.verified,
                                      size: 14,
                                      color: AppColors.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '@${p.instagramHandle}'
                                      '${p.instagramFollowers == null ? '' : ' · ${formatCompact(p.instagramFollowers!)} followers'}',
                                      style: AppText.sans(
                                        size: 13,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      p.headline,
                      style: AppText.serif(size: 17, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        TagPill(
                          p.available ? 'Available for work' : 'Busy right now',
                          icon: p.available
                              ? Icons.check_circle_outline
                              : Icons.schedule,
                        ),
                        if (p.experienceYears != null)
                          TagPill('${p.experienceYears} years experience'),
                        if (p.cities.isNotEmpty)
                          TagPill(
                            p.cities.join(', '),
                            icon: Icons.place_outlined,
                          ),
                        if (p.remoteOk) const TagPill('Works remotely'),
                        if (p.languages.isNotEmpty)
                          TagPill(
                            p.languages.join(', '),
                            icon: Icons.translate,
                          ),
                      ],
                    ),
                    if (!isMe) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          SmallButton(
                            key: const ValueKey('message-professional'),
                            label: 'Message',
                            onPressed: () => openDirectChat(
                              context,
                              userId: p.id,
                              name: p.name,
                              services: services,
                              marketplace: marketplace,
                            ),
                          ),
                          SmallButton(
                            label: isSaved ? 'Saved' : 'Save',
                            outlined: true,
                            onPressed: () => _s.setSaved(p.id, !isSaved),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (p.bio.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('About'),
                      Text(p.bio, style: AppText.sans(size: 15, height: 1.55)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const SectionTitle('Packages'),
              if (p.packages.isEmpty)
                Note(
                  p.rateFrom == null
                      ? 'No packages yet. Message ${p.name} for a quote.'
                      : 'Rates start at ${formatMoney(p.rateFrom)}. Message '
                            '${p.name} for a quote.',
                )
              else
                for (final k in p.packages) ...[
                  PackageCard(package: k),
                  const SizedBox(height: 10),
                ],
              if (p.portfolioLinks.isNotEmpty) ...[
                const SizedBox(height: 14),
                SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionTitle('Portfolio'),
                      for (final l in p.portfolioLinks)
                        TextButton.icon(
                          onPressed: () => openLink(l),
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: Text(
                            Uri.tryParse(l)?.host ?? l,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (!isMe) ...[
                const SizedBox(height: 20),
                SafetyLinks(
                  reportLabel: 'Report profile',
                  onReport: () => showReportSheet(
                    context,
                    service: marketplace ?? marketplaceService,
                    target: ReportTarget.user,
                    targetId: p.id,
                    subject: p.name,
                  ),
                  blockLabel: 'Block ${p.name}',
                  onBlock: () async {
                    final blocked = await confirmBlock(
                      context,
                      service: marketplace ?? marketplaceService,
                      userId: p.id,
                      name: p.name,
                    );
                    if (blocked && context.mounted) Navigator.of(context).pop();
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class PackageCard extends StatelessWidget {
  const PackageCard({super.key, required this.package, this.trailing});

  final ServicePackage package;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final k = package;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  k.title,
                  style: AppText.sans(size: 16, weight: FontWeight.w700),
                ),
              ),
              Text(
                k.priceLabel,
                style: AppText.sans(
                  size: 15,
                  weight: FontWeight.w700,
                  color: AppColors.accent,
                ),
              ),
              ?trailing,
            ],
          ),
          if (k.description.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              k.description,
              style: AppText.sans(size: 14, color: AppColors.textSecondary),
            ),
          ],
          if (k.deliverables.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final d in k.deliverables)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check, size: 16, color: AppColors.accent),
                    const SizedBox(width: 6),
                    Expanded(child: Text(d, style: AppText.sans(size: 14))),
                  ],
                ),
              ),
          ],
          if (k.deliveryDays != null) ...[
            const SizedBox(height: 6),
            Text(
              'Delivered in ${k.deliveryDays} day${k.deliveryDays == 1 ? '' : 's'}',
              style: AppText.sans(size: 13, color: AppColors.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}
