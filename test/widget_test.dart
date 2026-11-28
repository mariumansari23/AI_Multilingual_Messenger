import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';
import 'package:ai_multilingual_messenger/main.dart';
import 'package:ai_multilingual_messenger/data/repositories/auth_repository.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/chat_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';
import 'package:ai_multilingual_messenger/presentation/screens/welcome_screen.dart';

import 'helpers/mock_auth_repository.dart';

// ── Test app builder ──────────────────────────────────────────────────────────

/// Builds a testable app that bypasses Firebase initialisation by injecting a
/// [MockAuthRepository] instead of [FirebaseAuthRepository].
Widget buildTestApp({required IAuthRepository repository}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ChangeNotifierProvider(create: (_) => ChatProvider()),
      ChangeNotifierProvider(create: (_) => AuthProvider(repository)),
    ],
    child: Consumer<LanguageProvider>(
      builder: (context, langProvider, _) {
        return MaterialApp(
          theme: AppTheme.lightTheme,
          debugShowCheckedModeBanner: false,
          builder: (context, child) => Directionality(
            textDirection: langProvider.textDirection,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Consumer<AuthProvider>(
            builder: (context, auth, _) {
              if (auth.isAuthenticated) return const MainPlaceholderScreen();
              return const WelcomeScreen();
            },
          ),
        );
      },
    ),
  );
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  late MockAuthRepository mockRepo;

  setUp(() {
    mockRepo = MockAuthRepository();
  });

  tearDown(() {
    mockRepo.dispose();
  });

  // ── 1. App shows WelcomeScreen when unauthenticated ───────────────────────
  testWidgets('App shows WelcomeScreen when unauthenticated',
      (WidgetTester tester) async {
    await tester.pumpWidget(buildTestApp(repository: mockRepo));
    await tester.pumpAndSettle();

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(MainPlaceholderScreen), findsNothing);
  });

  // ── 2. WelcomeScreen has Get Started and Log In buttons ───────────────────
  testWidgets('WelcomeScreen has Get Started and Log In buttons',
      (WidgetTester tester) async {
    await tester.pumpWidget(buildTestApp(repository: mockRepo));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_get_started')), findsOneWidget);
    expect(find.byKey(const Key('btn_log_in')), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);
  });

  // ── 3. Tapping Log In navigates to LoginScreen ────────────────────────────
  testWidgets('Tapping Log In navigates to LoginScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(buildTestApp(repository: mockRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_log_in')));
    await tester.pumpAndSettle();

    // LoginScreen has a unique key on its submit button.
    expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
  });

  // ── 4. Tapping Get Started navigates to SignUpScreen ──────────────────────
  testWidgets('Tapping Get Started navigates to SignUpScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(buildTestApp(repository: mockRepo));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_get_started')));
    await tester.pumpAndSettle();

    // SignUpScreen has a unique key on its submit button.
    expect(find.byKey(const Key('signup_submit_button')), findsOneWidget);
  });

  // ── 5. LoginScreen submit with valid credentials navigates to HomeScreen ──
  testWidgets('LoginScreen submit with valid credentials navigates to HomeScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(buildTestApp(repository: mockRepo));
    await tester.pumpAndSettle();

    // Navigate to LoginScreen
    await tester.tap(find.byKey(const Key('btn_log_in')));
    await tester.pumpAndSettle();

    // Fill credentials
    await tester.enterText(
        find.byKey(const Key('login_email_field')), 'valid@example.com');
    await tester.enterText(
        find.byKey(const Key('login_password_field')), 'secret123');

    // Tap Log In
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    // After successful sign-in, user is returned to root which displays HomeScreen (MainPlaceholderScreen)
    expect(find.byType(MainPlaceholderScreen), findsOneWidget);
    expect(find.byKey(const Key('login_submit_button')), findsNothing);
  });

  // ── 6. LoginScreen submit with invalid credentials shows SnackBar error ────
  testWidgets('LoginScreen submit with invalid credentials shows SnackBar error',
      (WidgetTester tester) async {
    mockRepo.shouldFailNextAuth = true;
    mockRepo.failureCode = 'wrong-password';

    await tester.pumpWidget(buildTestApp(repository: mockRepo));
    await tester.pumpAndSettle();

    // Navigate to LoginScreen
    await tester.tap(find.byKey(const Key('btn_log_in')));
    await tester.pumpAndSettle();

    // Fill credentials
    await tester.enterText(
        find.byKey(const Key('login_email_field')), 'wrong@example.com');
    await tester.enterText(
        find.byKey(const Key('login_password_field')), 'badpass');

    // Tap Log In
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    // Expect error SnackBar
    expect(find.text('Incorrect email or password.'), findsOneWidget);
    // Button is no longer loading and is still present
    expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
    expect(find.text('Log In'), findsWidgets);
  });
}
