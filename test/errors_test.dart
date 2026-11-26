import 'dart:async' show TimeoutException;
import 'dart:io' show HandshakeException, SocketException;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/core/utils/errors.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('a bad internet reads as the internet (owner, 2026-11-16)', () {
    test('the failures of a phone that cannot reach the server are network errors', () {
      for (final e in <Object>[
        const SocketException('Failed host lookup: sfehzhtqtpuobnrvzvzp.supabase.co'),
        TimeoutException('request took too long'),
        const HandshakeException('Connection terminated during handshake'),
        Exception('ClientException with SocketException: Connection reset by peer'),
        Exception('Connection closed before full header was received'),
        Exception('Network is unreachable'),
        PlatformException(code: 'network_error'),
        AuthRetryableFetchException(message: 'no route to host'),
      ]) {
        expect(isNetworkError(e), isTrue, reason: '$e');
        expect(friendlyError(e), kNetworkErrorMessage, reason: '$e');
      }
    });

    test('the raw technical text never reaches a person', () {
      final text = friendlyError(Exception('ClientException with SocketException: Failed host lookup: x.supabase.co (OS Error: nodename nor servname provided)'));
      expect(text, isNot(contains('Socket')));
      expect(text, isNot(contains('supabase')));
    });

    test('an answer FROM the server is never a network error, whatever its words', () {
      expect(isNetworkError(const PostgrestException(message: 'remaining connection slots are reserved: connection refused', code: '53300')), isFalse);
      expect(isNetworkError(const FunctionException(status: 500, details: 'connection reset in the upstream')), isFalse);
      expect(isNetworkError(const AuthException('Invalid login credentials')), isFalse);
      expect(friendlyError(const PostgrestException(message: 'Insufficient coins', code: 'P0001')), 'Insufficient coins');
    });

    test('ordinary errors are untouched', () {
      expect(isNetworkError(Exception('Insufficient coins')), isFalse);
      expect(isNetworkError(Exception('offline')), isFalse);
      expect(friendlyError(Exception('Something specific')), 'Something specific');
    });
  });

  group('friendlyError', () {
    test('a database error shows its message', () {
      expect(
        friendlyError(const PostgrestException(message: 'You are banned from live permanently.', code: 'BN001')),
        'You are banned from live permanently.',
      );
    });

    test('an edge-function error shows the {error} it returned', () {
      expect(
        friendlyError(const FunctionException(status: 403, details: {'error': 'This device is banned permanently.', 'code': 'BN001'})),
        'This device is banned permanently.',
      );
    });

    test('an edge-function error with a text body shows that', () {
      expect(friendlyError(const FunctionException(status: 500, details: 'Boom')), 'Boom');
    });

    test('an edge-function error with nothing useful still says something', () {
      expect(friendlyError(const FunctionException(status: 502)), contains('502'));
    });

    test('a banned sign-in reads clearly', () {
      expect(friendlyError(AuthException('User is banned')), 'This account has been banned.');
      expect(friendlyError(AuthException('Invalid login credentials')), 'Invalid login credentials');
    });

    test('a plain Exception loses its prefix', () {
      expect(friendlyError(Exception('Nope')), 'Nope');
    });

    test('a plugin that did not answer is not shown as a raw PlatformException', () {
      final shown = friendlyError(PlatformException(
        code: 'channel-error',
        message: 'Unable to establish connection on channel: "dev.flutter.pigeon.google_sign_in_android.GoogleSignInApi.signIn".',
      ));
      expect(shown, isNot(contains('PlatformException')));
      expect(shown, isNot(contains('pigeon')));
      expect(shown, contains('email or phone'));
    });

    test('other device errors keep a readable message', () {
      expect(friendlyError(PlatformException(code: 'network_error')), contains('internet'));
      expect(friendlyError(PlatformException(code: 'x', message: 'Camera busy')), 'Camera busy');
      expect(friendlyError(PlatformException(code: 'x')), isNotEmpty);
    });
  });

  group('a server that is older than the app', () {
    test('a missing function or table reads as "not available yet", never as raw database text', () {
      const missingFn = PostgrestException(
        message: 'Could not find the function public.set_room_admin(p_user_id) in the schema cache',
        code: 'PGRST202',
      );
      const missingTable = PostgrestException(message: 'Could not find the table public.live_room_admins', code: 'PGRST205');
      expect(isMissingOnServer(missingFn), isTrue);
      expect(isMissingOnServer(missingTable), isTrue);
      expect(friendlyError(missingFn), "This isn't available yet. The server still needs its latest update.");
      expect(friendlyError(missingTable), friendlyError(missingFn));
    });

    test('Postgres undefined function / table codes count too', () {
      expect(isMissingOnServer(const PostgrestException(message: 'function x does not exist', code: '42883')), isTrue);
      expect(isMissingOnServer(const PostgrestException(message: 'relation x does not exist', code: '42P01')), isTrue);
    });

    test('an ordinary refusal is not mistaken for it, and other errors are not either', () {
      const refused = PostgrestException(message: 'Only the host can do this', code: 'P0001');
      expect(isMissingOnServer(refused), isFalse);
      expect(friendlyError(refused), 'Only the host can do this');
      expect(isMissingOnServer(Exception('boom')), isFalse);
    });
  });

  group('googleNativeSignInUnavailable', () {
    test('the plugin not answering, or Google refusing the build, means try the browser sign-in', () {
      expect(googleNativeSignInUnavailable(PlatformException(code: 'channel-error')), isTrue);
      expect(googleNativeSignInUnavailable(PlatformException(code: 'sign_in_failed')), isTrue);
    });

    test('a network problem, a cancel or any other error does not', () {
      expect(googleNativeSignInUnavailable(PlatformException(code: 'network_error')), isFalse);
      expect(googleNativeSignInUnavailable(PlatformException(code: 'sign_in_canceled')), isFalse);
      expect(googleNativeSignInUnavailable(Exception('boom')), isFalse);
      expect(googleNativeSignInUnavailable(AuthException('bad token')), isFalse);
    });
  });

  group('isLiveAccessError', () {
    test('a ban or a removal from the live counts', () {
      expect(isLiveAccessError(const PostgrestException(message: 'x', code: 'BN001')), isTrue);
      expect(isLiveAccessError(const PostgrestException(message: 'x', code: 'BN002')), isTrue);
      expect(isLiveAccessError(const FunctionException(status: 403, details: {'code': 'BN001'})), isTrue);
    });

    test('ordinary failures do not', () {
      expect(isLiveAccessError(const PostgrestException(message: 'x', code: '23505')), isFalse);
      expect(isLiveAccessError(const FunctionException(status: 500, details: 'Boom')), isFalse);
      expect(isLiveAccessError(Exception('offline')), isFalse);
    });

    test("being blocked from messaging is not a live error", () {
      const blocked = PostgrestException(message: "You can't message this user.", code: 'BN003');
      expect(isLiveAccessError(blocked), isFalse);
      expect(friendlyError(blocked), "You can't message this user.");
    });
  });
}
