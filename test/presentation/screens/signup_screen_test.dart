import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';
import 'package:ai_multilingual_messenger/presentation/screens/profile_setup_screen.dart';
import 'package:ai_multilingual_messenger/presentation/screens/signup_screen.dart';

import '../../helpers/mock_auth_repository.dart';

/// Controllable [MockAuthRepository] that can pause [signUp] on a [Completer]
/// and count invocations to verify double-submit guards.
class _ControllableSignUpRepo extends MockAuthRepository {
  int signUpCalls = 0;
  Completer<UserCredential>? pendingSignUp;

  @override
  Future<UserCredential> signUp({
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    if (pendingSignUp != null) {
      return pendingSignUp!.future;
    }
    return super.signUp(email: email, password: password);
  }
}

Widget _buildSignUpTestApp({
  required AuthProvider authProvider,
  NavigatorObserver? observer,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ChangeNotifierProvider.value(value: authProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      navigatorObservers: observer != null ? [observer] : const [],
      home: const SignUpScreen(),
    ),
  );
}

Future<void> _fillValidSignUpForm(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const Key('signup_email_field')),
    'newuser@example.com',
  );
  await tester.enterText(
    find.byKey(const Key('signup_password_field')),
    'password123',
  );
  await tester.enterText(
    find.byKey(const Key('signup_confirm_password_field')),
    'password123',
  );
}

void main() {
  late _ControllableSignUpRepo mockRepo;
  late AuthProvider authProvider;

  setUp(() {
    mockRepo = _ControllableSignUpRepo();
    authProvider = AuthProvider(mockRepo);
  });

  tearDown(() {
    authProvider.dispose();
    mockRepo.dispose();
  });

  testWidgets('rapid repeated submit taps only trigger a single signUp call',
      (WidgetTester tester) async {
    final completer = Completer<UserCredential>();
    mockRepo.pendingSignUp = completer;

    await tester.pumpWidget(_buildSignUpTestApp(authProvider: authProvider));
    await _fillValidSignUpForm(tester);

    final submitFinder = find.byKey(const Key('signup_submit_button'));
    await tester.ensureVisible(submitFinder);

    // Rapidly tap twice before pumping frames.
    await tester.tap(submitFinder);
    await tester.tap(submitFinder, warnIfMissed: false);
    await tester.pump();

    expect(mockRepo.signUpCalls, equals(1));

    // Submit button and login link must be disabled while in flight.
    final submitButton = tester.widget<ElevatedButton>(submitFinder);
    expect(submitButton.onPressed, isNull);
    final loginLink = tester.widget<TextButton>(
      find.byKey(const Key('signup_goto_login_button')),
    );
    expect(loginLink.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Complete signUp and settle navigation.
    completer.complete(MockUserCredential(
      MockUser(uid: 'u-1', email: 'newuser@example.com'),
    ));
    await tester.pumpAndSettle();

    expect(mockRepo.signUpCalls, equals(1));
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
  });

  testWidgets('keyboard submit while loading does not trigger duplicate signUp',
      (WidgetTester tester) async {
    final completer = Completer<UserCredential>();
    mockRepo.pendingSignUp = completer;

    await tester.pumpWidget(_buildSignUpTestApp(authProvider: authProvider));
    await _fillValidSignUpForm(tester);

    final submitFinder = find.byKey(const Key('signup_submit_button'));
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pump();

    // Trigger onFieldSubmitted on confirm password while loading.
    await tester.showKeyboard(find.byKey(const Key('signup_confirm_password_field')));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(mockRepo.signUpCalls, equals(1));

    completer.complete(MockUserCredential(
      MockUser(uid: 'u-2', email: 'newuser@example.com'),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
  });

  testWidgets('failed signUp restores button state and allows retry',
      (WidgetTester tester) async {
    final firstCompleter = Completer<UserCredential>();
    mockRepo.pendingSignUp = firstCompleter;

    await tester.pumpWidget(_buildSignUpTestApp(authProvider: authProvider));
    await _fillValidSignUpForm(tester);

    final submitFinder = find.byKey(const Key('signup_submit_button'));
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pump();

    expect(
      tester.widget<ElevatedButton>(submitFinder).onPressed,
      isNull,
    );

    // Fail the first attempt.
    firstCompleter.completeError(
      FirebaseAuthException(code: 'network-request-failed'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byType(SignUpScreen), findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(submitFinder).onPressed,
      isNotNull,
    );

    // Retry succeeds.
    mockRepo.pendingSignUp = null;
    await tester.tap(submitFinder);
    await tester.pumpAndSettle();

    expect(mockRepo.signUpCalls, equals(2));
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
  });

  testWidgets('disposing SignUpScreen while signUp is in flight does not throw',
      (WidgetTester tester) async {
    final completer = Completer<UserCredential>();
    mockRepo.pendingSignUp = completer;

    await tester.pumpWidget(_buildSignUpTestApp(authProvider: authProvider));
    await _fillValidSignUpForm(tester);

    final submitFinder = find.byKey(const Key('signup_submit_button'));
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pump();

    // Unmount SignUpScreen before signUp completes.
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));

    completer.complete(MockUserCredential(
      MockUser(uid: 'u-disposed', email: 'newuser@example.com'),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
