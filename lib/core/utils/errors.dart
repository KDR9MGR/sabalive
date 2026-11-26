import 'dart:async' show TimeoutException;
import 'dart:io' show HandshakeException, SocketException;

import 'package:flutter/services.dart' show PlatformException;
import 'package:supabase_flutter/supabase_flutter.dart';

/// What a person is told when the INTERNET (not the app) let them down.
const String kNetworkErrorMessage = 'Check your internet connection and try again.';

/// True when [error] is the phone failing to reach the server (no signal, a dropped or very slow connection, a DNS or TLS failure, a client-side timeout) rather than the
/// server answering "no". Users read the raw text of such an error ("ClientException with SocketException: Failed host lookup ...") as "the app is broken"
/// (owner, 2026-11-16), so [friendlyError] turns it into [kNetworkErrorMessage].
///
/// An answer FROM the server (a Postgrest or function error, an auth refusal) is never a network error, whatever words its message holds ("too many connections").
bool isNetworkError(Object error) {
  if (error is SocketException || error is TimeoutException || error is HandshakeException || error is AuthRetryableFetchException) return true;
  if (error is PlatformException) return error.code == 'network_error';
  if (error is PostgrestException || error is FunctionException || error is AuthException) return false;
  final text = error.toString().toLowerCase();
  const phrases = [
    'socketexception',
    'clientexception',
    'handshakeexception',
    'timeoutexception',
    'failed host lookup',
    'no address associated with hostname',
    'connection closed',
    'connection reset',
    'connection refused',
    'connection abort',
    'connection timed out',
    'network is unreachable',
    'software caused connection abort',
    'broken pipe',
  ];
  return phrases.any(text.contains);
}

/// Unwraps Supabase's exception types to their plain message instead of the
/// verbose `PostgrestException(message: ..., code: ...)` toString().
String friendlyError(Object error) => isNetworkError(error) ? kNetworkErrorMessage : _friendly(error);

String _friendly(Object error) => switch (error) {
      AuthException(:final message) => _authMessage(message),
      PostgrestException() when isMissingOnServer(error) =>
        "This isn't available yet. The server still needs its latest update.",
      PostgrestException(:final message) => message,
      FunctionException() => _functionMessage(error),
      PlatformException() => _platformMessage(error),
      Exception() => error.toString().replaceFirst('Exception: ', ''),
      _ => error.toString(),
    };

String _authMessage(String message) =>
    message.toLowerCase().contains('banned')
        ? 'This account has been banned.'
        : message;

/// The edge functions answer errors as `{"error": "...", "code": "..."}`.
String _functionMessage(FunctionException e) {
  final details = e.details;
  if (details is Map && details['error'] is String) {
    return details['error'] as String;
  }
  if (details is String && details.trim().isNotEmpty) return details;
  return e.reasonPhrase ?? 'The request failed (${e.status}).';
}

/// True when the database has no such function or table (yet): PostgREST's PGRST202 / PGRST205 or Postgres's
/// 42883 / 42P01. It means the app is newer than the server's last update, not that the person did anything wrong.
bool isMissingOnServer(Object error) {
  if (error is! PostgrestException) return false;
  return const {'PGRST202', 'PGRST205', '42883', '42P01'}.contains(error.code) ||
      error.message.contains('Could not find the function') ||
      error.message.contains('Could not find the table');
}

/// SQLSTATEs the database raises for the ban system. (BN003, "can't message
/// this user", needs no handling: its message is already readable.)
const banCode = 'BN001'; // banned (account, live or device)
const removedCode = 'BN002'; // removed from a live by the host / blocked by them

String? _codeOf(Object error) => switch (error) {
      PostgrestException(:final code) => code,
      FunctionException(:final details) =>
        details is Map ? details['code'] as String? : null,
      _ => null,
    };

/// True when [error] means the user may not be in this live (banned, or removed
/// by the host) — as opposed to an ordinary failure worth ignoring or retrying.
bool isLiveAccessError(Object error) {
  final code = _codeOf(error);
  return code == banCode || code == removedCode;
}

/// A device-side failure (a plugin that did not answer, Play Services refusing) should
/// never reach a person as `PlatformException(channel-error, Unable to establish
/// connection on channel: "dev.flutter.pigeon...`.
String _platformMessage(PlatformException e) => switch (e.code) {
      'channel-error' ||
      'sign_in_failed' =>
        "Google sign-in isn't available on this phone right now. Use your email or phone number instead.",
      'network_error' => kNetworkErrorMessage,
      _ => (e.message?.trim().isNotEmpty ?? false)
          ? e.message!
          : 'Something went wrong on this device. Please try again.',
    };

/// True when the on-device Google sign-in itself could not run (its plugin did not
/// answer, or Play Services refused the request) — the person did not cancel and it is
/// not a network problem — so the browser-based Google sign-in should be tried instead.
bool googleNativeSignInUnavailable(Object error) =>
    error is PlatformException &&
    (error.code == 'channel-error' || error.code == 'sign_in_failed');
