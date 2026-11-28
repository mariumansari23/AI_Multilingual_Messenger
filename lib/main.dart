import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/chat_repository.dart';
import 'firebase_options.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/providers/chat_provider.dart';
import 'presentation/providers/language_provider.dart';
import 'presentation/screens/home_screen.dart';
import 'presentation/screens/welcome_screen.dart';
import 'services/speech_transcription_service.dart';
import 'services/voice_playback_service.dart';
import 'services/voice_recording_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // Firebase may already be initialized (e.g., during hot-restart in dev).
    // Silently continue; the app will still function.
  }
  runApp(const MyApp());
}

/// Root application widget.
///
/// Registers [LanguageProvider], [ChatProvider], and [AuthProvider] at the
/// application level via [MultiProvider]. Auth-aware routing is handled by
/// a [Consumer<AuthProvider>] that swaps between [WelcomeScreen] and
/// [MainPlaceholderScreen] based on authentication state.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => VoiceRecordingService()),
        ChangeNotifierProvider(create: (_) => VoicePlaybackService()),
        Provider(create: (_) => SpeechTranscriptionService()),
        ChangeNotifierProvider(
          create: (_) => ChatProvider(
            repository: FirebaseChatRepository(),
            populateSamples: false,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(FirebaseAuthRepository()),
        ),
      ],
      child: Consumer<LanguageProvider>(
        builder: (context, languageProvider, _) {
          return MaterialApp(
            title: 'AI Multilingual Messenger',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            builder: (context, child) {
              return Directionality(
                textDirection: languageProvider.textDirection,
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: Consumer<AuthProvider>(
              builder: (context, auth, _) {
                if (auth.state == AuthState.unauthenticated) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted &&
                        context.read<AuthProvider>().state ==
                            AuthState.unauthenticated) {
                      context.read<ChatProvider>().clearSession();
                    }
                  });
                }
                if (auth.isAuthenticated) {
                  return const MainPlaceholderScreen();
                }
                return const WelcomeScreen();
              },
            ),
          );
        },
      ),
    );
  }
}

/// Authenticated home screen wrapper.
///
/// Aliased with [MainPlaceholderScreen] for backwards compatibility with widget tests,
/// rendering the complete [HomeScreen] conversation interface.
class MainPlaceholderScreen extends StatelessWidget {
  const MainPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const HomeScreen();
  }
}
