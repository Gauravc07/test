import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shor/backend/auth_service.dart';
import 'package:shor/backend/services_service.dart';
import 'package:shor/screens/home_shell.dart';
import 'package:shor/screens/messages_tab.dart';
import 'package:shor/screens/services/dm_chat_page.dart';
import 'package:shor/screens/services/find_services_tab.dart';
import 'package:shor/screens/services/my_services_page.dart';
import 'package:shor/theme/app_text.dart';

import 'marketplace_test.dart' show pump, tapText;
import 'support/fake_services.dart';
import 'support/fakes.dart';

const professionalAccount = Account(
  id: 'pro-me',
  email: 'meera@edits.test',
  role: AccountRole.professional,
  fullName: 'Meera Joshi',
);

void main() {
  AppText.useGoogleFonts = false;
  late FakeServices services;

  setUp(() {
    services = FakeServices(userId: creatorId);
    servicesService = services;
  });

  group('validation', () {
    test('a profile needs a headline and a profession to be listed', () {
      final p = ServiceProfile(id: 'x', listed: true, headline: 'Editor');
      expect(p.problem, contains('headline of at least 10'));
      p.headline = 'Reels editor for creators';
      expect(p.problem, 'Choose at least one profession.');
      p.professions.add(Profession.videoEditor);
      expect(p.problem, isNull);
      p.portfolioLinks = ['http://insecure.example.com'];
      expect(p.problem, contains('https://'));
    });

    test('packages need a name and sensible numbers', () {
      expect(const ServicePackage(title: 'Hi').problem, isNotNull);
      expect(
        const ServicePackage(title: 'Reel edit', deliveryDays: 0).problem,
        contains('1 to 365'),
      );
      expect(
        const ServicePackage(title: 'Reel edit', price: 1500).problem,
        isNull,
      );
      expect(
        const ServicePackage(
          title: 'Retainer',
          price: 20000,
          unit: PriceUnit.perMonth,
        ).priceLabel,
        '₹20,000/month',
      );
    });

    test('professions map to database names', () {
      expect(Profession.socialMediaManager.dbName, 'social_media_manager');
      expect(Profession.fromDb('anchor_host'), Profession.anchorHost);
    });
  });

  testWidgets('creators find, filter and save professionals', (tester) async {
    await pump(tester, Scaffold(body: FindServicesTab(services: services)));
    expect(find.text('Meera Joshi'), findsOneWidget);
    expect(find.text('Arjun Talent Co'), findsOneWidget);
    expect(
      find.text('From ₹1,500'),
      findsNothing,
      reason: 'the fake has no package minimum; rate shows on the profile',
    );

    // Filter to talent managers.
    await tester.tap(find.byKey(const ValueKey('profession-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Talent manager').last);
    await tester.pumpAndSettle();
    expect(find.text('Meera Joshi'), findsNothing);
    expect(find.text('Arjun Talent Co'), findsOneWidget);

    await tester.tap(find.byTooltip('Save').first);
    await tester.pumpAndSettle();
    expect(services.saved, {'pro-2'});
  });

  testWidgets('a profile shows packages and opens a direct chat', (
    tester,
  ) async {
    await pump(
      tester,
      ServiceProfilePage(id: 'pro-1', services: services),
      size: const Size(1280, 2400),
    );
    expect(find.text('Reel edit'), findsOneWidget);
    expect(find.text('₹1,500/video'), findsOneWidget);
    expect(find.text('1 reel up to 60s'), findsOneWidget);
    expect(find.text('Delivered in 2 days'), findsOneWidget);

    await tapText(tester, 'Message');
    expect(find.byType(DmChatPage), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('dm-input')),
      'Hi Meera, are you free next week?',
    );
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Hi Meera, are you free next week?'), findsOneWidget);
    expect(services.messagesByThread.values.single.single.senderId, creatorId);
  });

  testWidgets('direct chats appear in Messages', (tester) async {
    final t = await services.openThread('pro-1');
    await services.send(t, 'Hello!');
    await pump(
      tester,
      MessagesTab(
        service: FakeMarketplace(userId: creatorId),
        services: services,
      ),
    );
    expect(find.text('Direct messages'), findsOneWidget);
    expect(find.text('Meera Joshi'), findsOneWidget);
    expect(find.text('Hello!'), findsOneWidget);
  });

  testWidgets('members build their service profile and packages', (
    tester,
  ) async {
    await pump(
      tester,
      MyServicesPage(services: services),
      size: const Size(1280, 3200),
    );
    // Listing before it's ready is refused with a clear reason.
    await tester.tap(find.byKey(const ValueKey('service-listed')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Save profile');
    expect(find.textContaining('headline of at least 10'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('service-headline')),
      'Food photographer for cafes and brands',
    );
    await tapText(tester, 'Photographer');
    await tapText(tester, 'Save profile');
    expect(services.profiles[creatorId]!.listed, isTrue);
    expect(services.profiles[creatorId]!.professions, [
      Profession.photographer,
    ]);

    await tapText(tester, 'Add package');
    await tester.enterText(
      find.byKey(const ValueKey('package-title')),
      'Cafe shoot',
    );
    await tester.enterText(find.byKey(const ValueKey('package-price')), '6000');
    await tester.tap(find.byKey(const ValueKey('package-save')));
    await tester.pumpAndSettle();
    expect(find.text('Cafe shoot'), findsOneWidget);
    expect(find.text('₹6,000'), findsOneWidget);
  });

  testWidgets('professionals get Services, Messages and Profile tabs', (
    tester,
  ) async {
    services.userId = professionalAccount.id;
    await pump(
      tester,
      HomeShell(
        auth: FakeAuth(professionalAccount),
        marketplace: FakeMarketplace(userId: professionalAccount.id),
        instagram: FakeInstagram(),
        initialTab: HomeTab.services,
      ),
    );
    expect(find.byType(FindServicesTab), findsOneWidget);
    await tapText(tester, 'Profile');
    expect(find.byType(MyServicesEditor), findsOneWidget);
    expect(find.text('Offer your services'), findsNothing);
    expect(find.text('Campaigns'), findsNothing);
  });
}
