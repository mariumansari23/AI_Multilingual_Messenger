import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import 'package:ai_multilingual_messenger/presentation/widgets/message_bubble.dart';

void main() {
  final testTime = DateTime(2026, 11, 13, 14, 30); // 2:30 PM

  Widget buildBubbleHarness(
    MessageModel message, {
    required bool isMe,
    bool isTranslating = false,
    String? targetLanguageCode,
    VoidCallback? onTranslate,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: MessageBubble(
          message: message,
          isMe: isMe,
          isTranslating: isTranslating,
          targetLanguageCode: targetLanguageCode,
          onTranslate: onTranslate,
        ),
      ),
    );
  }

  group('MessageBubble alignment and metadata', () {
    testWidgets('renders sent message aligned to right with status icon',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_sent_1',
        chatId: 'chat_1',
        senderId: 'user_me',
        senderName: 'You',
        receiverId: 'user_other',
        originalContent: 'Hello there!',
        originalLanguage: 'en',
        status: MessageStatus.sent,
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: true));

      // Alignment check
      final alignFinder = find.byType(Align);
      expect(alignFinder, findsOneWidget);
      final alignWidget = tester.widget<Align>(alignFinder);
      expect(alignWidget.alignment, equals(Alignment.centerRight));

      // Content & metadata
      expect(find.text('Hello there!'), findsOneWidget);
      expect(find.text('EN'), findsOneWidget);
      expect(find.text('2:30 PM'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);

      // Sender name is omitted for sent messages
      expect(find.text('You'), findsNothing);
    });

    testWidgets('renders received message aligned to left with sender name',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_recv_1',
        chatId: 'chat_1',
        senderId: 'user_other',
        senderName: 'Fatima',
        receiverId: 'user_me',
        originalContent: 'Good morning',
        originalLanguage: 'en',
        status: MessageStatus.sent,
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: false));

      final alignFinder = find.byType(Align);
      final alignWidget = tester.widget<Align>(alignFinder);
      expect(alignWidget.alignment, equals(Alignment.centerLeft));

      expect(find.text('Fatima'), findsOneWidget);
      expect(find.text('Good morning'), findsOneWidget);
      expect(find.text('EN'), findsOneWidget);
      expect(find.text('2:30 PM'), findsOneWidget);

      // No status icon for received messages
      expect(find.byIcon(Icons.check), findsNothing);
    });

    testWidgets('renders sending status with access_time icon for outgoing message',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_sending_ui',
        chatId: 'chat_1',
        senderId: 'user_me',
        senderName: 'You',
        receiverId: 'user_other',
        originalContent: 'Sending...',
        originalLanguage: 'en',
        status: MessageStatus.sending,
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: true));

      expect(find.byIcon(Icons.access_time), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byIcon(Icons.done_all), findsNothing);
    });

    testWidgets('renders delivered status with done_all icon',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_delivered_ui',
        chatId: 'chat_1',
        senderId: 'user_me',
        senderName: 'You',
        receiverId: 'user_other',
        originalContent: 'Delivered!',
        originalLanguage: 'en',
        status: MessageStatus.delivered,
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: true));

      final icon = tester.widget<Icon>(find.byIcon(Icons.done_all));
      expect(icon.color, isNot(equals(Colors.lightBlueAccent)));
    });

    testWidgets('renders seen status with lightBlueAccent done_all icon',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_seen_ui',
        chatId: 'chat_1',
        senderId: 'user_me',
        senderName: 'You',
        receiverId: 'user_other',
        originalContent: 'Seen!',
        originalLanguage: 'en',
        status: MessageStatus.seen,
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: true));

      final icon = tester.widget<Icon>(find.byIcon(Icons.done_all));
      expect(icon.color, equals(Colors.lightBlueAccent));
    });
  });

  group('MessageBubble text direction isolation', () {
    testWidgets('Arabic message has RTL Directionality inside bubble',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_ar_1',
        chatId: 'chat_1',
        senderId: 'user_other',
        senderName: 'Fatima',
        receiverId: 'user_me',
        originalContent: 'مرحباً بك في المحادثة',
        originalLanguage: 'ar',
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: false));

      expect(find.text('مرحباً بك في المحادثة'), findsOneWidget);
      expect(find.text('AR'), findsOneWidget);

      // Verify Directionality widget around text is RTL
      final textFinder = find.text('مرحباً بك في المحادثة');
      final directionalityFinder = find.ancestor(
        of: textFinder,
        matching: find.byType(Directionality),
      );
      final directionality = tester.widget<Directionality>(directionalityFinder.first);
      expect(directionality.textDirection, equals(TextDirection.rtl));
    });

    testWidgets('Urdu message has RTL Directionality inside bubble',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_ur_1',
        chatId: 'chat_1',
        senderId: 'user_me',
        senderName: 'You',
        receiverId: 'user_other',
        originalContent: 'آپ کیسے ہیں؟',
        originalLanguage: 'ur',
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: true));

      expect(find.text('آپ کیسے ہیں؟'), findsOneWidget);
      expect(find.text('UR'), findsOneWidget);

      final textFinder = find.text('آپ کیسے ہیں؟');
      final directionalityFinder = find.ancestor(
        of: textFinder,
        matching: find.byType(Directionality),
      );
      final directionality = tester.widget<Directionality>(directionalityFinder.first);
      expect(directionality.textDirection, equals(TextDirection.rtl));
    });

    testWidgets('English message has LTR Directionality inside bubble',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_en_1',
        chatId: 'chat_1',
        senderId: 'user_me',
        senderName: 'You',
        receiverId: 'user_other',
        originalContent: 'Simple English text',
        originalLanguage: 'en',
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: true));

      final textFinder = find.text('Simple English text');
      final directionalityFinder = find.ancestor(
        of: textFinder,
        matching: find.byType(Directionality),
      );
      final directionality = tester.widget<Directionality>(directionalityFinder.first);
      expect(directionality.textDirection, equals(TextDirection.ltr));
    });
  });

  group('MessageBubble translation preview', () {
    testWidgets('renders translation container when translatedContent is present',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_trans_1',
        chatId: 'chat_1',
        senderId: 'user_other',
        senderName: 'Fatima',
        receiverId: 'user_me',
        originalContent: 'صباح الخير',
        originalLanguage: 'ar',
        translatedContent: 'Good morning',
        targetLanguage: 'en',
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(message, isMe: false));

      expect(find.text('صباح الخير'), findsOneWidget);
      expect(find.text('Good morning'), findsOneWidget);
      expect(find.text('EN'), findsWidgets);
      expect(find.byIcon(Icons.translate), findsOneWidget);
    });

    testWidgets('shows translate button when message is untranslated and target language differs',
        (tester) async {
      bool translatedCalled = false;
      final message = MessageModel.create(
        id: 'msg_untrans_1',
        chatId: 'chat_1',
        senderId: 'user_other',
        senderName: 'Fatima',
        receiverId: 'user_me',
        originalContent: 'Hello world',
        originalLanguage: 'en',
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(
        message,
        isMe: false,
        targetLanguageCode: 'ur',
        onTranslate: () => translatedCalled = true,
      ));

      expect(find.byKey(const Key('translate_button')), findsOneWidget);
      expect(find.text('Translate to UR'), findsOneWidget);

      await tester.tap(find.byKey(const Key('translate_button')));
      await tester.pump();

      expect(translatedCalled, isTrue);
    });

    testWidgets('shows loading spinner when isTranslating is true', (tester) async {
      final message = MessageModel.create(
        id: 'msg_translating_1',
        chatId: 'chat_1',
        senderId: 'user_other',
        senderName: 'Fatima',
        receiverId: 'user_me',
        originalContent: 'Translating text...',
        originalLanguage: 'en',
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(
        message,
        isMe: false,
        isTranslating: true,
        targetLanguageCode: 'ur',
      ));

      expect(find.byKey(const Key('translation_spinner')), findsOneWidget);
      expect(find.text('Translating…'), findsOneWidget);
      expect(find.byKey(const Key('translate_button')), findsNothing);
    });

    testWidgets('hides translate button if original language matches target language',
        (tester) async {
      final message = MessageModel.create(
        id: 'msg_same_lang',
        chatId: 'chat_1',
        senderId: 'user_other',
        senderName: 'Fatima',
        receiverId: 'user_me',
        originalContent: 'Same language',
        originalLanguage: 'en',
        timestamp: testTime,
      );

      await tester.pumpWidget(buildBubbleHarness(
        message,
        isMe: false,
        targetLanguageCode: 'en',
        onTranslate: () {},
      ));

      expect(find.byKey(const Key('translate_button')), findsNothing);
    });
  });
}
