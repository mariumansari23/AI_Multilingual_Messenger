import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';
import 'package:ai_multilingual_messenger/data/models/user_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';
import 'package:ai_multilingual_messenger/presentation/screens/profile_setup_screen.dart';

import '../../helpers/mock_auth_repository.dart';

/// Controllable [MockAuthRepository] that can pause [createPublicProfile] on a
/// [Completer] and count calls to verify double-submit guards.
class _ControllableProfileSetupRepo extends MockAuthRepository {
  int createProfileCalls = 0;
  Completer<void>? pendingCreateProfile;

  @override
  Future<void> createPublicProfile(UserModel profile) async {
    createProfileCalls++;
    if (pendingCreateProfile != null) {
      await pendingCreateProfile!.future;
    }
    return super.createPublicProfile(profile);
  }
}

Widget _buildProfileSetupTestApp({
  required AuthProvider authProvider,
  Widget? rootHome,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ChangeNotifierProvider.value(value: authProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: rootHome ?? const ProfileSetupScreen(),
    ),
  );
}

void main() {
  late _ControllableProfileSetupRepo mockRepo;
  late AuthProvider authProvider;

  setUp(() async {
    mockRepo = _ControllableProfileSetupRepo();
    authProvider = AuthProvider(mockRepo);
    await authProvider.signUp(
      email: 'setup@example.com',
      password: 'password123',
    );
    await Future<void>.delayed(Duration.zero);
  });

  tearDown(() {
    authProvider.dispose();
    mockRepo.dispose();
  });

  testWidgets(
      'rapid repeated Continue taps only trigger a single profile creation',
      (WidgetTester tester) async {
    final completer = Completer<void>();
    mockRepo.pendingCreateProfile = completer;

    await tester.pumpWidget(
      _buildProfileSetupTestApp(
        authProvider: authProvider,
        rootHome: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ProfileSetupScreen(),
                ),
              ),
              child: const Text('Open Setup'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Setup'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('profile_display_name_field')),
      'Alice Johnson',
    );

    final continueFinder = find.byKey(const Key('profile_continue_button'));
    await tester.ensureVisible(continueFinder);

    // Rapidly tap Continue twice.
    await tester.tap(continueFinder);
    await tester.tap(continueFinder, warnIfMissed: false);
    await tester.pump();

    expect(mockRepo.createProfileCalls, equals(1));

    // Continue button and language picker must be disabled while saving.
    expect(
      tester.widget<ElevatedButton>(continueFinder).onPressed,
      isNull,
    );
    expect(
      tester
          .widget<InkWell>(find.byKey(const Key('profile_language_picker')))
          .onTap,
      isNull,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Complete profile creation and verify popUntil returns to root once.
    completer.complete();
    await tester.pumpAndSettle();

    expect(mockRepo.createProfileCalls, equals(1));
    expect(find.text('Open Setup'), findsOneWidget);
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(authProvider.userProfile?.displayName, equals('Alice Johnson'));
  });

  testWidgets('failed profile creation restores button state and allows retry',
      (WidgetTester tester) async {
    final firstCompleter = Completer<void>();
    mockRepo.pendingCreateProfile = firstCompleter;

    await tester.pumpWidget(
      _buildProfileSetupTestApp(authProvider: authProvider),
    );

    await tester.enterText(
      find.byKey(const Key('profile_display_name_field')),
      'Bob Smith',
    );

    final continueFinder = find.byKey(const Key('profile_continue_button'));
    await tester.ensureVisible(continueFinder);
    await tester.tap(continueFinder);
    await tester.pump();

    expect(
      tester.widget<ElevatedButton>(continueFinder).onPressed,
      isNull,
    );

    // Fail the first attempt.
    firstCompleter.completeError(Exception('Firestore unavailable'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(continueFinder).onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<InkWell>(find.byKey(const Key('profile_language_picker')))
          .onTap,
      isNotNull,
    );

    // Retry succeeds.
    mockRepo.pendingCreateProfile = null;
    await tester.tap(continueFinder);
    await tester.pumpAndSettle();

    expect(mockRepo.createProfileCalls, equals(2));
    expect(authProvider.userProfile?.displayName, equals('Bob Smith'));
  });

  testWidgets(
      'disposing ProfileSetupScreen while createUserProfile is in flight does not throw',
      (WidgetTester tester) async {
    final completer = Completer<void>();
    mockRepo.pendingCreateProfile = completer;

    await tester.pumpWidget(
      _buildProfileSetupTestApp(authProvider: authProvider),
    );

    await tester.enterText(
      find.byKey(const Key('profile_display_name_field')),
      'Charlie',
    );

    final continueFinder = find.byKey(const Key('profile_continue_button'));
    await tester.ensureVisible(continueFinder);
    await tester.tap(continueFinder);
    await tester.pump();

    // Unmount ProfileSetupScreen before save completes.
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));

    completer.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
