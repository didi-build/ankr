// The app's long-lived parts, made once at open and handed to the screens: sign-in, the API client
// and the data cache with its copy on the phone. Signing out, or a 401 from any request, forgets
// the token and every kept answer.

import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import 'auth/auth_client.dart';
import 'auth/credentials.dart';
import 'auth/sign_in.dart';
import 'auth/token_store.dart';
import 'data/api.dart';
import 'data/data_cache.dart';
import 'data/database.dart';

class AppServices {
  AppServices({
    required http.Client client,
    required Uri baseUrl,
    required Credentials credentials,
    required TokenStore tokens,
    AnswerStore? answers,
  }) : signIn = SignInFlow(
         client: AuthClient(client, baseUrl),
         credentials: credentials,
         tokens: tokens,
       ),
       cache = DataCache(store: answers) {
    api = AnkrApi(
      client: client,
      baseUrl: baseUrl,
      token: () async => signIn.token,
      onSignedOut: () {
        if (signIn.step == SignInStep.signedIn) signIn.sessionEnded();
        cache.clear();
      },
    );
  }

  /// The phone's real parts: Android's account sheet, encrypted storage and SQLite.
  static Future<AppServices> open(Uri baseUrl) async {
    final Database db = await openAnkrDatabase();
    return AppServices(
      client: http.Client(),
      baseUrl: baseUrl,
      credentials: const PlatformCredentials(),
      tokens: const SecureTokenStore(),
      answers: SqliteAnswerStore(db),
    );
  }

  final SignInFlow signIn;
  final DataCache cache;
  late final AnkrApi api;

  /// Reads what the phone kept, then decides sign-in. Call once at open.
  Future<void> start() async {
    await cache.restore();
    await signIn.start();
  }

  /// Sign out: the server session, the token and every kept answer.
  Future<void> signOut() async {
    await signIn.signOut();
    await cache.clear();
  }
}
