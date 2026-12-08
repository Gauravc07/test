import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shor/backend/marketplace_service.dart';
import 'package:shor/screens/brand/brand_campaign_page.dart';
import 'package:shor/screens/brand/campaign_editor_page.dart';
import 'package:shor/screens/creator/campaign_detail_page.dart';
import 'package:shor/theme/app_text.dart';
import 'package:shor/widgets/choice_toggle.dart';

import 'marketplace_test.dart' show pump, tapText;
import 'support/fakes.dart';

const _questions = [
  ApplicationQuestion(
    id: 'ig',
    label: 'Link to your best reel',
    type: QuestionType.url,
    required: true,
  ),
  ApplicationQuestion(
    id: 'diet',
    label: 'Food preference',
    type: QuestionType.singleChoice,
    required: true,
    options: ['Veg', 'Non-veg'],
  ),
  ApplicationQuestion(
    id: 'plus1',
    label: 'Bringing a plus one?',
    type: QuestionType.yesNo,
  ),
];

void main() {
  AppText.useGoogleFonts = false;

  group('answer checks match the database', () {
    test('links, numbers, choices and required questions', () {
      const url = ApplicationQuestion(
        id: 'a',
        label: 'Portfolio',
        type: QuestionType.url,
        required: true,
      );
      expect(url.check(''), 'Please answer this question.');
      expect(url.check('instagram.com/x'), isNotNull);
      expect(url.check('https://instagram.com/x'), isNull);
      const n = ApplicationQuestion(
        id: 'b',
        label: 'Followers',
        type: QuestionType.number,
      );
      expect(n.check(null), isNull, reason: 'optional');
      expect(n.check('lots'), 'Enter a number.');
      expect(n.check(24000), isNull);
      expect(_questions[1].check('Keto'), 'Pick one of the choices.');
      expect(_questions[1].check('Veg'), isNull);
      expect(_questions[2].check('yes'), 'Choose yes or no.');
    });

    test('a brand question needs a label and real choices', () {
      expect(
        const ApplicationQuestion(
          id: 'q',
          label: 'Hi',
          type: QuestionType.number,
        ).problem,
        isNotNull,
      );
      expect(
        const ApplicationQuestion(
          id: 'q',
          label: 'Pick one',
          type: QuestionType.singleChoice,
          options: ['A', 'a'],
        ).problem,
        'Choices must be different.',
      );
      expect(_questions[1].problem, isNull);
    });

    test('questions round-trip through JSON', () {
      final back = ApplicationQuestion.listFromJson([
        for (final q in _questions) q.toJson(),
      ]);
      expect(back.map((q) => q.type), _questions.map((q) => q.type));
      expect(back[1].options, ['Veg', 'Non-veg']);
    });
  });

  testWidgets('brand creates an offline event with an application form', (
    tester,
  ) async {
    final m = FakeMarketplace(userId: brandId);
    await pump(
      tester,
      CampaignEditorPage(service: m),
      size: const Size(1280, 5000),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Campaign name'),
      'Launch night',
    );
    tester
        .widget<ChoiceToggle<CampaignFormat>>(
          find.byKey(const ValueKey('campaign-format')),
        )
        .onChanged(CampaignFormat.offline);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('event-venue')), findsOneWidget);

    // Missing venue, city and time are caught before saving.
    await tapText(tester, 'Save draft');
    expect(find.text('Enter the venue'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('event-venue')),
      'The Studio',
    );
    await tester.enterText(find.byKey(const ValueKey('event-city')), 'Pune');

    // Add a choice question.
    tester
        .widget<TextButton>(find.byKey(const ValueKey('add-question')))
        .onPressed!();
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('question-label')),
      'Food preference',
    );
    await tester.tap(find.byKey(const ValueKey('question-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One choice').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('question-options')),
      'Veg\nNon-veg',
    );
    await tester.tap(find.byKey(const ValueKey('question-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1. Food preference'), findsOneWidget);

    // Still needs a start time.
    await tapText(tester, 'Save draft');
    expect(find.text('Choose when the event starts.'), findsOneWidget);
  });

  testWidgets('creators answer the form; required answers are enforced', (
    tester,
  ) async {
    final m = FakeMarketplace(userId: creatorId);
    m.addCampaign(
      id: 'ev',
      title: 'Launch night',
      payout: 3000,
      format: CampaignFormat.offline,
      eventVenue: 'The Studio',
      eventCity: 'Pune',
      eventStartsAt: DateTime(2026, 12, 19, 18, 30),
      questions: _questions,
    );
    await pump(
      tester,
      CampaignDetailPage(campaignId: 'ev', service: m),
      size: const Size(1280, 2400),
    );
    expect(find.text('Offline event'), findsOneWidget);
    expect(find.textContaining('Sat 19 Dec, 6:30 pm'), findsWidgets);
    expect(find.textContaining('The Studio'), findsWidgets);

    await tapText(tester, 'Apply now');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Your pitch'),
      'I host food walks across Pune every weekend.',
    );
    await tapText(tester, 'Send application');
    expect(m.collabs.values.where((c) => c.campaignId == 'ev'), isEmpty);
    expect(find.text('Please answer this question.'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('answer-ig')),
      'https://instagram.com/riya',
    );
    await tapText(tester, 'Veg');
    await tapText(tester, 'Yes');
    await tapText(tester, 'Send application');
    final c = m.collabs.values.singleWhere((c) => c.campaignId == 'ev');
    expect(c.applicationAnswers, {
      'ig': 'https://instagram.com/riya',
      'diet': 'Veg',
      'plus1': true,
    });
  });

  testWidgets('brands read the answers on each application', (tester) async {
    final m = FakeMarketplace(userId: creatorId);
    m.addCampaign(id: 'ev', title: 'Launch night', questions: _questions);
    await m.apply(
      'ev',
      pitch: 'Pick me, I love launches.',
      answers: {'ig': 'https://instagram.com/riya', 'diet': 'Non-veg'},
    );
    m.userId = brandId;
    await pump(tester, BrandCampaignPage(campaignId: 'ev', service: m));
    expect(find.textContaining('Link to your best reel'), findsOneWidget);
    expect(find.textContaining('https://instagram.com/riya'), findsOneWidget);
    expect(find.textContaining('Non-veg'), findsOneWidget);
  });
}
