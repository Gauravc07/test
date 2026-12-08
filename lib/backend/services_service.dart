import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/format.dart';
import 'marketplace_service.dart'
    show MarketplaceFailure, friendlyDatabaseError, marketplaceRevision;

/// What professionals offer. Matches public.service_professions().
enum Profession {
  talentManager('Talent manager'),
  socialMediaManager('Social media manager'),
  videoEditor('Video editor'),
  photographer('Photographer'),
  videographer('Videographer'),
  graphicDesigner('Graphic designer'),
  contentWriter('Content writer'),
  model('Model'),
  makeupArtist('Makeup artist'),
  stylist('Stylist'),
  ugcCreator('UGC creator'),
  voiceArtist('Voice artist'),
  anchorHost('Anchor / host'),
  eventPlanner('Event planner'),
  prAgency('PR agency'),
  adsSpecialist('Ads specialist'),
  webDeveloper('Web developer'),
  other('Other');

  const Profession(this.label);

  final String label;

  String get dbName =>
      name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  static Profession? fromDb(Object? v) {
    for (final p in values) {
      if (p.dbName == v) return p;
    }
    return null;
  }

  static List<Profession> listFromDb(Object? v) => [
    if (v is List)
      for (final x in v) ?fromDb(x),
  ];
}

enum PriceUnit {
  fixed('fixed', ''),
  perMonth('per_month', '/month'),
  perHour('per_hour', '/hour'),
  perDay('per_day', '/day'),
  perVideo('per_video', '/video'),
  perPost('per_post', '/post');

  const PriceUnit(this.dbName, this.suffix);

  final String dbName;
  final String suffix;

  String get label => switch (this) {
    fixed => 'Fixed price',
    perMonth => 'Per month',
    perHour => 'Per hour',
    perDay => 'Per day',
    perVideo => 'Per video',
    perPost => 'Per post',
  };

  static PriceUnit fromDb(Object? v) =>
      values.firstWhere((u) => u.dbName == v, orElse: () => fixed);
}

List<String> _strings(Object? v) => [
  if (v is List)
    for (final x in v) '$x',
];

num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');

/// One package a professional sells, e.g. "Reel edit · ₹1,500/video".
class ServicePackage {
  const ServicePackage({
    this.id,
    required this.title,
    this.description = '',
    this.deliverables = const [],
    this.price,
    this.unit = PriceUnit.fixed,
    this.deliveryDays,
    this.position = 0,
  });

  factory ServicePackage.fromRow(Map<String, dynamic> r) => ServicePackage(
    id: r['id'] as String?,
    title: r['title'] as String? ?? '',
    description: r['description'] as String? ?? '',
    deliverables: _strings(r['deliverables']),
    price: _num(r['price']),
    unit: PriceUnit.fromDb(r['price_unit']),
    deliveryDays: (r['delivery_days'] as num?)?.toInt(),
    position: (r['position'] as num?)?.toInt() ?? 0,
  );

  final String? id;
  final String title;
  final String description;
  final List<String> deliverables;

  /// Null: price on request.
  final num? price;
  final PriceUnit unit;
  final int? deliveryDays;
  final int position;

  String get priceLabel => price == null
      ? 'Price on request'
      : '${formatMoney(price)}${unit.suffix}';

  Map<String, dynamic> toRow() => {
    'title': title.trim(),
    'description': description.trim().isEmpty ? null : description.trim(),
    'deliverables': [
      for (final d in deliverables)
        if (d.trim().isNotEmpty) d.trim(),
    ],
    'price': price,
    'price_unit': unit.dbName,
    'delivery_days': deliveryDays,
    'position': position,
  };

  /// Why this package can't be saved, or null.
  String? get problem {
    if (title.trim().length < 3 || title.trim().length > 80) {
      return 'Give the package a name of 3 to 80 characters.';
    }
    if (description.length > 1000) {
      return 'Keep the description under 1,000 characters.';
    }
    final items = [
      for (final d in deliverables)
        if (d.trim().isNotEmpty) d,
    ];
    if (items.length > 10) return 'List at most 10 deliverables.';
    if (items.any((d) => d.trim().length > 120)) {
      return 'Keep each deliverable under 120 characters.';
    }
    if (price != null && price! < 0) return 'The price can’t be negative.';
    if (deliveryDays != null && (deliveryDays! < 1 || deliveryDays! > 365)) {
      return 'Delivery time must be 1 to 365 days.';
    }
    return null;
  }
}

/// A member's service listing: what they do, for whom, and for how much.
class ServiceProfile {
  ServiceProfile({
    required this.id,
    this.displayName = '',
    this.headline = '',
    this.bio = '',
    List<Profession>? professions,
    this.experienceYears,
    List<String>? cities,
    List<String>? languages,
    this.rateFrom,
    this.available = true,
    this.remoteOk = true,
    List<String>? portfolioLinks,
    this.listed = false,
    this.instagramVerified = false,
    this.instagramHandle,
    this.instagramFollowers,
    this.minPackagePrice,
    this.packageCount = 0,
    this.ratingAverage,
    this.ratingCount = 0,
    this.role,
    List<ServicePackage>? packages,
  }) : professions = professions ?? [],
       cities = cities ?? [],
       languages = languages ?? [],
       portfolioLinks = portfolioLinks ?? [],
       packages = packages ?? [];

  factory ServiceProfile.fromRow(Map<String, dynamic> r) => ServiceProfile(
    id: r['id'] as String,
    displayName:
        r['display_name'] as String? ?? r['full_name'] as String? ?? '',
    headline: r['headline'] as String? ?? '',
    bio: r['bio'] as String? ?? '',
    professions: Profession.listFromDb(r['professions']),
    experienceYears: (r['experience_years'] as num?)?.toInt(),
    cities: _strings(r['cities']),
    languages: _strings(r['languages']),
    rateFrom: _num(r['rate_from']),
    available: r['available'] as bool? ?? true,
    remoteOk: r['remote_ok'] as bool? ?? true,
    portfolioLinks: _strings(r['portfolio_links']),
    listed: r['listed'] as bool? ?? false,
    instagramVerified: r['instagram_verified'] as bool? ?? false,
    instagramHandle: r['instagram_handle'] as String?,
    instagramFollowers: (r['instagram_followers'] as num?)?.toInt(),
    minPackagePrice: _num(r['min_package_price']),
    packageCount: (r['package_count'] as num?)?.toInt() ?? 0,
    ratingAverage: _num(r['rating_average']),
    ratingCount: (r['rating_count'] as num?)?.toInt() ?? 0,
    role: r['role'] as String?,
  );

  final String id;
  String displayName;
  String headline;
  String bio;
  List<Profession> professions;
  int? experienceYears;
  List<String> cities;
  List<String> languages;
  num? rateFrom;
  bool available;
  bool remoteOk;
  List<String> portfolioLinks;
  bool listed;
  final bool instagramVerified;
  final String? instagramHandle;
  final int? instagramFollowers;
  final num? minPackagePrice;
  final int packageCount;
  final num? ratingAverage;
  final int ratingCount;

  /// creator, brand or professional.
  final String? role;
  List<ServicePackage> packages;

  String get name => displayName.trim().isEmpty ? 'Shor member' : displayName;

  String get professionsLabel => professions.map((p) => p.label).join(' · ');

  /// "From ₹1,500", using the cheapest package or the starting rate.
  String? get startingPrice {
    final p = minPackagePrice ?? rateFrom;
    return p == null ? null : 'From ${formatMoney(p)}';
  }

  /// What still stops this profile from appearing in search, or null.
  String? get listingProblem {
    if (headline.trim().length < 10) {
      return 'Write a headline of at least 10 characters.';
    }
    if (professions.isEmpty) return 'Choose at least one profession.';
    return null;
  }

  /// Why the profile can't be saved, or null.
  String? get problem {
    if (headline.length > 120) return 'Keep the headline under 120 characters.';
    if (bio.length > 2000) {
      return 'Keep the about section under 2,000 characters.';
    }
    if (professions.length > 5) return 'Choose at most 5 professions.';
    if (experienceYears != null &&
        (experienceYears! < 0 || experienceYears! > 60)) {
      return 'Experience must be 0 to 60 years.';
    }
    if (cities.length > 10 || languages.length > 10) {
      return 'List at most 10 cities and 10 languages.';
    }
    if (portfolioLinks.length > 6) return 'Add at most 6 portfolio links.';
    final https = RegExp(r'^https://[^\s/]+\.[^\s]+$', caseSensitive: false);
    if (portfolioLinks.any((l) => !https.hasMatch(l) || l.length > 500)) {
      return 'Portfolio links must be full https:// links.';
    }
    if (listed) return listingProblem;
    return null;
  }

  Map<String, dynamic> toRow() => {
    'headline': headline.trim().isEmpty ? null : headline.trim(),
    'bio': bio.trim().isEmpty ? null : bio.trim(),
    'professions': [for (final p in professions) p.dbName],
    'experience_years': experienceYears,
    'cities': [
      for (final c in cities)
        if (c.trim().isNotEmpty) c.trim(),
    ],
    'languages': [
      for (final l in languages)
        if (l.trim().isNotEmpty) l.trim(),
    ],
    'rate_from': rateFrom,
    'available': available,
    'remote_ok': remoteOk,
    'portfolio_links': [for (final l in portfolioLinks) l.trim()],
    'listed': listed,
  };
}

class ServiceFilter {
  const ServiceFilter({
    this.query = '',
    this.profession,
    this.city = '',
    this.availableOnly = false,
    this.savedOnly = false,
  });

  final String query;
  final Profession? profession;
  final String city;
  final bool availableOnly;
  final bool savedOnly;

  ServiceFilter copyWith({
    String? query,
    Profession? Function()? profession,
    String? city,
    bool? availableOnly,
    bool? savedOnly,
  }) => ServiceFilter(
    query: query ?? this.query,
    profession: profession == null ? this.profession : profession(),
    city: city ?? this.city,
    availableOnly: availableOnly ?? this.availableOnly,
    savedOnly: savedOnly ?? this.savedOnly,
  );
}

/// A direct conversation with another member.
class DmThread {
  const DmThread({
    required this.id,
    required this.otherId,
    required this.otherName,
    this.lastMessage,
    this.lastMessageAt,
    this.unread = 0,
  });

  final String id;
  final String otherId;
  final String otherName;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final int unread;
}

class DmMessage {
  const DmMessage({
    required this.id,
    required this.threadId,
    required this.senderId,
    required this.body,
    this.createdAt,
    this.readAt,
  });

  factory DmMessage.fromRow(Map<String, dynamic> r) => DmMessage(
    id: r['id'] as String,
    threadId: r['thread_id'] as String,
    senderId: r['sender_id'] as String?,
    body: r['body'] as String? ?? '',
    createdAt: parseTimestamp(r['created_at']),
    readAt: parseTimestamp(r['read_at']),
  );

  final String id;
  final String threadId;

  /// Null if the sender deleted their account.
  final String? senderId;
  final String body;
  final DateTime? createdAt;
  final DateTime? readAt;
}

/// Service listings, search and direct messages.
abstract class ServicesService {
  String? get currentUserId;

  Future<List<ServiceProfile>> search(ServiceFilter filter);

  /// A listed profile with its packages (or your own, listed or not).
  Future<ServiceProfile> profile(String id);

  /// The signed-in member's service profile; created on first use.
  Future<ServiceProfile> myProfile();
  Future<void> saveMyProfile(ServiceProfile profile);
  Future<ServicePackage> savePackage(ServicePackage package);
  Future<void> deletePackage(String id);

  Future<Set<String>> savedIds();
  Future<void> setSaved(String providerId, bool saved);

  /// Opens (or finds) a direct thread with [userId]. Returns its ID.
  Future<String> openThread(String userId);
  Future<List<DmThread>> threads();
  Stream<List<DmMessage>> messages(String threadId);
  Future<void> send(String threadId, String body);
  Future<void> markRead(String threadId);
}

ServicesService servicesService = SupabaseServicesService();

class SupabaseServicesService implements ServicesService {
  SupabaseClient get _db => Supabase.instance.client;

  @override
  String? get currentUserId => _db.auth.currentUser?.id;

  String get _uid {
    final id = currentUserId;
    if (id == null) throw const MarketplaceFailure('Please log in again.');
    return id;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on MarketplaceFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw MarketplaceFailure(friendlyDatabaseError(e.code, e.message));
    } catch (_) {
      throw const MarketplaceFailure(
        'Could not reach Shor. Check your connection and try again.',
      );
    }
  }

  Future<T> _mutate<T>(Future<T> Function() run) async {
    final r = await _guard(run);
    marketplaceRevision.value++;
    return r;
  }

  @override
  Future<List<ServiceProfile>> search(ServiceFilter f) => _guard(() async {
    var q = _db.from('service_directory').select();
    if (f.profession != null) {
      q = q.contains('professions', [f.profession!.dbName]);
    }
    if (f.availableOnly) q = q.eq('available', true);
    if (f.city.trim().isNotEmpty) {
      q = q.contains('cities', [f.city.trim()]);
    }
    final text = f.query.trim().replaceAll(RegExp(r'[,()%*]'), ' ');
    if (text.isNotEmpty) {
      q = q.or('display_name.ilike.%$text%,headline.ilike.%$text%');
    }
    if (f.savedOnly) {
      final saved = await savedIds();
      if (saved.isEmpty) return const <ServiceProfile>[];
      q = q.inFilter('id', saved.toList());
    }
    final rows = await q
        .neq('id', currentUserId ?? '')
        .order('available', ascending: false)
        .order('rating_count', ascending: false)
        .order('updated_at', ascending: false)
        .limit(60);
    return [for (final r in rows) ServiceProfile.fromRow(r)];
  });

  Future<List<ServicePackage>> _packages(String providerId) async {
    final rows = await _db
        .from('service_packages')
        .select()
        .eq('provider_id', providerId)
        .order('position')
        .order('created_at');
    return [for (final r in rows) ServicePackage.fromRow(r)];
  }

  @override
  Future<ServiceProfile> profile(String id) => _guard(() async {
    final row = id == currentUserId
        ? await _ownRow()
        : await _db
              .from('service_directory')
              .select()
              .eq('id', id)
              .maybeSingle();
    if (row == null) {
      throw const MarketplaceFailure('This profile isn’t available.');
    }
    return ServiceProfile.fromRow(row)..packages = await _packages(id);
  });

  Future<Map<String, dynamic>?> _ownRow() async {
    final own = await _db
        .from('service_profiles')
        .select('*, profiles(full_name)')
        .eq('id', _uid)
        .maybeSingle();
    if (own == null) return null;
    final p = own['profiles'];
    return {...own, 'display_name': p is Map ? p['full_name'] : null};
  }

  @override
  Future<ServiceProfile> myProfile() => _guard(() async {
    var row = await _ownRow();
    if (row == null) {
      await _db.from('service_profiles').insert({'id': _uid});
      row = await _ownRow();
    }
    return ServiceProfile.fromRow(row!)..packages = await _packages(_uid);
  });

  @override
  Future<void> saveMyProfile(ServiceProfile p) => _mutate(() async {
    final problem = p.problem;
    if (problem != null) throw MarketplaceFailure(problem);
    await _db.from('service_profiles').update(p.toRow()).eq('id', _uid);
  });

  @override
  Future<ServicePackage> savePackage(ServicePackage k) => _mutate(() async {
    final problem = k.problem;
    if (problem != null) throw MarketplaceFailure(problem);
    final row = k.id == null
        ? await _db
              .from('service_packages')
              .insert({...k.toRow(), 'provider_id': _uid})
              .select()
              .single()
        : await _db
              .from('service_packages')
              .update(k.toRow())
              .eq('id', k.id!)
              .select()
              .single();
    return ServicePackage.fromRow(row);
  });

  @override
  Future<void> deletePackage(String id) => _mutate(() async {
    await _db.from('service_packages').delete().eq('id', id);
  });

  @override
  Future<Set<String>> savedIds() => _guard(() async {
    final rows = await _db.from('service_saves').select('provider_id');
    return {for (final r in rows) r['provider_id'] as String};
  });

  @override
  Future<void> setSaved(String providerId, bool saved) => _mutate(() async {
    if (saved) {
      await _db.from('service_saves').upsert({
        'user_id': _uid,
        'provider_id': providerId,
      }, ignoreDuplicates: true);
    } else {
      await _db.from('service_saves').delete().eq('provider_id', providerId);
    }
  });

  @override
  Future<String> openThread(String userId) => _guard(() async {
    return await _db.rpc('open_dm', params: {'p_other': userId}) as String;
  });

  @override
  Future<List<DmThread>> threads() => _guard(() async {
    final me = _uid;
    final rows = await _db
        .from('dm_threads')
        .select(
          'id, user_a, user_b, last_message_at, '
          'dm_messages(body, sender_id, read_at, created_at)',
        )
        .order('last_message_at', ascending: false, nullsFirst: false)
        .order('created_at', referencedTable: 'dm_messages', ascending: false)
        .limit(1, referencedTable: 'dm_messages');
    final others = {
      for (final r in rows)
        (r['user_a'] == me ? r['user_b'] : r['user_a']) as String,
    };
    final names = await _names(others);
    final unread = await _unreadCounts();
    return [
      for (final r in rows)
        () {
          final other =
              (r['user_a'] == me ? r['user_b'] : r['user_a']) as String;
          final last = (r['dm_messages'] as List?)?.firstOrNull as Map?;
          return DmThread(
            id: r['id'] as String,
            otherId: other,
            otherName: names[other] ?? 'Shor member',
            lastMessage: last?['body'] as String?,
            lastMessageAt: parseTimestamp(r['last_message_at']),
            unread: unread[r['id']] ?? 0,
          );
        }(),
    ];
  });

  Future<Map<String, int>> _unreadCounts() async {
    final rows = await _db
        .from('dm_messages')
        .select('thread_id')
        .neq('sender_id', _uid)
        .isFilter('read_at', null);
    final out = <String, int>{};
    for (final r in rows) {
      final t = r['thread_id'] as String;
      out[t] = (out[t] ?? 0) + 1;
    }
    return out;
  }

  /// Display names (brand company names where set).
  Future<Map<String, String>> _names(Set<String> ids) async {
    if (ids.isEmpty) return const {};
    final rows = await _db
        .from('profiles')
        .select('id, full_name, brand_profiles(company_name)')
        .inFilter('id', ids.toList());
    return {
      for (final r in rows)
        r['id'] as String: () {
          final b = r['brand_profiles'];
          final company = b is Map ? b['company_name'] as String? : null;
          final name = (company ?? r['full_name'] as String? ?? '').trim();
          return name.isEmpty ? 'Shor member' : name;
        }(),
    };
  }

  @override
  Stream<List<DmMessage>> messages(String threadId) => _db
      .from('dm_messages')
      .stream(primaryKey: ['id'])
      .eq('thread_id', threadId)
      .order('created_at', ascending: true)
      .map((rows) => rows.map(DmMessage.fromRow).toList());

  @override
  Future<void> send(String threadId, String body) => _guard(() async {
    await _db.from('dm_messages').insert({
      'thread_id': threadId,
      'body': body.trim(),
    });
  });

  @override
  Future<void> markRead(String threadId) => _guard(() async {
    await _db
        .from('dm_messages')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('thread_id', threadId)
        .neq('sender_id', _uid)
        .isFilter('read_at', null);
  });
}
