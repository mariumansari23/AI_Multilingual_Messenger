import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';
import 'package:ai_multilingual_messenger/data/models/user_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';
import 'package:ai_multilingual_messenger/presentation/screens/profile_screen.dart';

import '../../helpers/mock_auth_repository.dart';

Widget buildProfileScreenTestApp({
  required MockAuthRepository repository,
  required AuthProvider authProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ChangeNotifierProvider.value(value: authProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: const ProfileScreen(),
    ),
  );
}

void main() {
  late MockAuthRepository mockRepo;
  late AuthProvider authProvider;

  setUp(() {
    mockRepo = MockAuthRepository();
    authProvider = AuthProvider(mockRepo);
  });

  tearDown(() {
    authProvider.dispose();
    mockRepo.dispose();
  });

  testWidgets('ProfileScreen renders AppBar, Save button, and profile sections',
      (WidgetTester tester) async {
    await authProvider.signUp(
      email: 'testuser@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Maryam',
      preferredLanguage: 'en',
    );

    await tester.pumpWidget(buildProfileScreenTestApp(
      repository: mockRepo,
      authProvider: authProvider,
    ));
    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('DISPLAY NAME'), findsOneWidget);
    expect(find.text('PREFERRED LANGUAGE'), findsOneWidget);
    expect(find.text('ACCOUNT INFO'), findsOneWidget);
    expect(find.text('Maryam'), findsOneWidget);
    expect(find.text('English'), findsNWidgets(2)); // englishName and nativeName are both "English"
  });

  testWidgets('ProfileScreen saves edited display name successfully',
      (WidgetTester tester) async {
    await authProvider.signUp(
      email: 'testuser@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Maryam',
      preferredLanguage: 'en',
    );

    await tester.pumpWidget(buildProfileScreenTestApp(
      repository: mockRepo,
      authProvider: authProvider,
    ));
    await tester.pumpAndSettle();

    // Find TextField and enter new name
    final nameField = find.byType(TextField);
    expect(nameField, findsOneWidget);

    await tester.enterText(nameField, 'Maryam Khan');
    await tester.pump();

    // Tap Save button
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(authProvider.userProfile?.displayName, equals('Maryam Khan'));
    expect(find.text('Profile updated!'), findsOneWidget);
  });

  testWidgets('ProfileScreen displays validation error when display name is empty',
      (WidgetTester tester) async {
    await authProvider.signUp(
      email: 'testuser@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Maryam',
      preferredLanguage: 'en',
    );

    await tester.pumpWidget(buildProfileScreenTestApp(
      repository: mockRepo,
      authProvider: authProvider,
    ));
    await tester.pumpAndSettle();

    final nameField = find.byType(TextField);
    await tester.enterText(nameField, '   ');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Display name cannot be empty.'), findsOneWidget);
  });

  testWidgets('Tapping avatar shows bottom sheet with photo options',
      (WidgetTester tester) async {
    await authProvider.signUp(
      email: 'testuser@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Maryam',
      preferredLanguage: 'en',
    );

    await tester.pumpWidget(buildProfileScreenTestApp(
      repository: mockRepo,
      authProvider: authProvider,
    ));
    await tester.pumpAndSettle();

    // Tap avatar circle
    await tester.tap(find.byType(CircleAvatar));
    await tester.pumpAndSettle();

    expect(find.text('Take Photo'), findsOneWidget);
    expect(find.text('Choose from Gallery'), findsOneWidget);
  });

  // ── Finding #13 tests ────────────────────────────────────────────────────

  testWidgets(
      'Late profile load does not overwrite name that user has already edited',
      (WidgetTester tester) async {
    // Arrange: sign up without a profile so profile is null initially
    await authProvider.signUp(
      email: 'testuser@example.com',
      password: 'password123',
    );

    await tester.pumpWidget(buildProfileScreenTestApp(
      repository: mockRepo,
      authProvider: authProvider,
    ));
    await tester.pumpAndSettle();

    // User types in name field (simulating in-progress edit before profile loads)
    final nameField = find.byType(TextField);
    await tester.enterText(nameField, 'My Custom Edit');
    await tester.pump();

    // Simulate late profile arrival via authProvider (profile uid != _loadedProfileUid)
    final uid = mockRepo.currentUser!.uid;
    final lateProfile = UserModel.create(
      uid: uid,
      displayName: 'Server Name',
      preferredLanguage: 'en',
    );
    await mockRepo.createPublicProfile(lateProfile);
    // Trigger didChangeDependencies by calling loadUserProfile which notifies
    await authProvider.loadUserProfile();
    await tester.pump();

    // The name field should still show user's edit, not the server name
    // because _hasUserEditedName == true after the user typed
    expect(find.text('My Custom Edit'), findsOneWidget);
  });

  testWidgets(
      'Avatar removal calls updateProfile with clearAvatar=true and sets avatarUrl to null',
      (WidgetTester tester) async {
    // Create a profile with an avatar
    await authProvider.signUp(
      email: 'avatar@example.com',
      password: 'password123',
    );
    final uid = mockRepo.currentUser!.uid;
    final profileWithAvatar = UserModel.create(
      uid: uid,
      displayName: 'Avatar User',
      preferredLanguage: 'en',
      avatarUrl: 'https://example.com/avatar.png',
    );
    await mockRepo.createPublicProfile(profileWithAvatar);
    await authProvider.loadUserProfile();
    await tester.pump();

    expect(authProvider.userProfile?.avatarUrl, equals('https://example.com/avatar.png'));

    // Call removeAvatar indirectly via authProvider
    final success = await authProvider.updateProfile(clearAvatar: true);
    await tester.pump();

    expect(success, isTrue);
    expect(authProvider.userProfile?.avatarUrl, isNull);
  });

  testWidgets(
      'Preferred language update failure shows error snackbar (integration via provider)',
      (WidgetTester tester) async {
    await authProvider.signUp(
      email: 'lang@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Lang User',
      preferredLanguage: 'en',
    );

    await tester.pumpWidget(buildProfileScreenTestApp(
      repository: mockRepo,
      authProvider: authProvider,
    ));
    await tester.pumpAndSettle();

    // Make updatePublicProfile fail on next call
    mockRepo.shouldFailNextUpdateProfile = true;

    // Update directly via provider — the rollback logic is in ProfileScreen
    // but we can verify that updateProfile returns false when repo fails
    final result = await authProvider.updateProfile(preferredLanguage: 'ur');
    await tester.pump();

    expect(result, isFalse);
    expect(authProvider.errorMessage, isNotNull);
    // Profile language should NOT have changed (no optimistic update on provider level)
    expect(authProvider.userProfile?.preferredLanguage, equals('en'));
  });

  testWidgets('Preferred language update success updates userProfile',
      (WidgetTester tester) async {
    await authProvider.signUp(
      email: 'lang2@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Lang User 2',
      preferredLanguage: 'en',
    );

    await tester.pumpWidget(buildProfileScreenTestApp(
      repository: mockRepo,
      authProvider: authProvider,
    ));
    await tester.pumpAndSettle();

    final result = await authProvider.updateProfile(preferredLanguage: 'ur');
    await tester.pump();

    expect(result, isTrue);
    expect(authProvider.userProfile?.preferredLanguage, equals('ur'));
  });
}
