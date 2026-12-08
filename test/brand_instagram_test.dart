import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shor/backend/marketplace_service.dart';
import 'package:shor/screens/creator/campaign_detail_page.dart';
import 'package:shor/screens/home_shell.dart';
import 'package:shor/screens/instagram_dashboard_page.dart';
import 'package:shor/theme/app_text.dart';

import 'instagram_dashboard_test.dart' show FakeInstagramService;
import 'marketplace_test.dart' show pump, shell, tapText;
import 'support/fakes.dart';

void main() {
  AppText.useGoogleFonts = false;

  testWidgets('brands have an Insights tab with brand wording', (tester) async {
    await pump(tester, shell(FakeMarketplace(userId: brandId), brand: true));
    await tapText(tester, 'Insights');
    expect(find.byType(InstagramDashboardPage), findsOneWidget);
    final page = tester.widget<InstagramDashboardPage>(
      find.byType(InstagramDashboardPage),
    );
    expect(page.forBrand, isTrue);
  });

  testWidgets('the brand connect screen talks about creators, not brands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: InstagramDashboardPage(
          service: FakeInstagramService(null),
          forBrand: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('BRAND INSIGHTS'), findsOneWidget);
    expect(
      find.textContaining('verified Instagram on your campaigns'),
      findsOne,
    );
    expect(find.text('CREATOR INSIGHTS'), findsNothing);
  });

  testWidgets('seven tabs fit on a small phone', (tester) async {
    await pump(
      tester,
      shell(FakeMarketplace(userId: brandId), brand: true),
      size: const Size(320, 700),
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Insights'), findsOneWidget);
    expect(find.byTooltip('Account'), findsOneWidget);
  });

  testWidgets('creators see a brand’s verified Instagram on its campaign', (
    tester,
  ) async {
    final m = FakeMarketplace(userId: creatorId);
    m.campaigns['camp-ig'] = Campaign.fromRow({
      'id': 'camp-ig',
      'brand_id': brandId,
      'title': 'Glow serum',
      'status': 'active',
      'brand_profiles': {
        'company_name': 'Glow Labs',
        'instagram_handle': 'glowlabs',
        'instagram_followers': 48200,
        'instagram_verified': true,
      },
    });
    await pump(tester, CampaignDetailPage(campaignId: 'camp-ig', service: m));
    expect(find.byKey(const ValueKey('brand-instagram')), findsOneWidget);
    expect(find.textContaining('@glowlabs'), findsOneWidget);
    expect(find.textContaining('48.2K followers'), findsOneWidget);
  });

  test('an unverified brand handle is ignored', () {
    final c = Campaign.fromRow({
      'id': 'c',
      'brand_id': 'b',
      'title': 'T',
      'brand_profiles': {
        'company_name': 'X',
        'instagram_handle': 'fake',
        'instagram_verified': false,
      },
    });
    expect(c.brandInstagramHandle, isNull);
  });

  test('HomeTab still has an Insights tab', () {
    expect(HomeTab.values, contains(HomeTab.insights));
  });
}
