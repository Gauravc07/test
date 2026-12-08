import 'dart:async';

import 'package:shor/backend/marketplace_service.dart';
import 'package:shor/backend/services_service.dart';

/// In-memory services marketplace and direct messages for tests.
class FakeServices implements ServicesService {
  FakeServices({required this.userId}) {
    profiles['pro-1'] = ServiceProfile(
      id: 'pro-1',
      displayName: 'Meera Joshi',
      headline: 'Reels editor for beauty and food creators',
      bio: 'Four years editing for creators across Pune and Mumbai.',
      professions: [Profession.videoEditor],
      experienceYears: 4,
      cities: ['Pune'],
      languages: ['Hindi', 'English'],
      listed: true,
      packages: [
        const ServicePackage(
          id: 'pkg-1',
          title: 'Reel edit',
          deliverables: ['1 reel up to 60s', '2 revisions'],
          price: 1500,
          unit: PriceUnit.perVideo,
          deliveryDays: 2,
        ),
      ],
    );
    profiles['pro-2'] = ServiceProfile(
      id: 'pro-2',
      displayName: 'Arjun Talent Co',
      headline: 'Talent management for creators with 50K+ followers',
      professions: [Profession.talentManager],
      experienceYears: 7,
      cities: ['Mumbai'],
      listed: true,
    );
  }

  String userId;
  final profiles = <String, ServiceProfile>{};
  final saved = <String>{};
  final threadsById = <String, (String, String)>{};
  final messagesByThread = <String, List<DmMessage>>{};
  final _streams = <String, StreamController<List<DmMessage>>>{};
  int _seq = 0;

  @override
  String? get currentUserId => userId;

  void _changed() => marketplaceRevision.value++;

  @override
  Future<List<ServiceProfile>> search(ServiceFilter f) async => [
    for (final p in profiles.values)
      if (p.listed &&
          p.id != userId &&
          (f.profession == null || p.professions.contains(f.profession)) &&
          (!f.savedOnly || saved.contains(p.id)) &&
          (!f.availableOnly || p.available) &&
          (f.city.trim().isEmpty || p.cities.contains(f.city.trim())) &&
          (f.query.trim().isEmpty ||
              '${p.displayName} ${p.headline}'.toLowerCase().contains(
                f.query.trim().toLowerCase(),
              )))
        p,
  ];

  @override
  Future<ServiceProfile> profile(String id) async =>
      profiles[id] ??
      (throw const MarketplaceFailure('This profile isn’t available.'));

  @override
  Future<ServiceProfile> myProfile() async =>
      profiles.putIfAbsent(userId, () => ServiceProfile(id: userId));

  @override
  Future<void> saveMyProfile(ServiceProfile p) async {
    final problem = p.problem;
    if (problem != null) throw MarketplaceFailure(problem);
    profiles[userId] = p;
    _changed();
  }

  @override
  Future<ServicePackage> savePackage(ServicePackage k) async {
    final problem = k.problem;
    if (problem != null) throw MarketplaceFailure(problem);
    final me = await myProfile();
    if (k.id == null && me.packages.length >= 6) {
      throw const MarketplaceFailure('You can offer at most 6 packages.');
    }
    final stored = ServicePackage(
      id: k.id ?? 'pkg-${++_seq}',
      title: k.title,
      description: k.description,
      deliverables: k.deliverables,
      price: k.price,
      unit: k.unit,
      deliveryDays: k.deliveryDays,
      position: k.position,
    );
    _changed();
    return stored;
  }

  @override
  Future<void> deletePackage(String id) async => _changed();

  @override
  Future<Set<String>> savedIds() async => {...saved};

  @override
  Future<void> setSaved(String providerId, bool on) async {
    on ? saved.add(providerId) : saved.remove(providerId);
    _changed();
  }

  @override
  Future<String> openThread(String other) async {
    if (other == userId) {
      throw const MarketplaceFailure('You can’t message yourself.');
    }
    for (final e in threadsById.entries) {
      final (a, b) = e.value;
      if ({a, b}.containsAll({userId, other})) return e.key;
    }
    final id = 'dm-${++_seq}';
    threadsById[id] = (userId, other);
    messagesByThread[id] = [];
    return id;
  }

  @override
  Future<List<DmThread>> threads() async => [
    for (final e in threadsById.entries)
      if (e.value.$1 == userId || e.value.$2 == userId)
        () {
          final other = e.value.$1 == userId ? e.value.$2 : e.value.$1;
          final msgs = messagesByThread[e.key]!;
          return DmThread(
            id: e.key,
            otherId: other,
            otherName: profiles[other]?.name ?? 'Shor member',
            lastMessage: msgs.isEmpty ? null : msgs.last.body,
            lastMessageAt: msgs.isEmpty ? null : msgs.last.createdAt,
            unread: msgs
                .where((m) => m.senderId != userId && m.readAt == null)
                .length,
          );
        }(),
  ];

  StreamController<List<DmMessage>> _ctrl(String thread) => _streams
      .putIfAbsent(thread, () => StreamController<List<DmMessage>>.broadcast());

  @override
  Stream<List<DmMessage>> messages(String threadId) async* {
    yield List.of(messagesByThread[threadId] ?? const []);
    yield* _ctrl(threadId).stream;
  }

  @override
  Future<void> send(String threadId, String body) async {
    final list = messagesByThread[threadId]!;
    list.add(
      DmMessage(
        id: 'm-${++_seq}',
        threadId: threadId,
        senderId: userId,
        body: body.trim(),
        createdAt: DateTime.now(),
      ),
    );
    _ctrl(threadId).add(List.of(list));
  }

  @override
  Future<void> markRead(String threadId) async {}
}
