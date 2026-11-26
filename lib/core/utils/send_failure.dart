import 'package:flutter/material.dart' hide Text;

import '../i18n/text.dart';
import 'errors.dart';

/// The line shown when a chat message did not leave because of the internet and the person can tap Retry.
const String kMessageNotSentMessage = 'Message not sent. Check your internet and tap Retry.';

/// Tells the person a chat message did not go out (owner, 2026-11-16: a failure on a weak connection must read as the internet's fault, not the app's).
///
/// A failure caused by the internet says so and, when [onRetry] is given, offers Retry; any other failure (the server said no: banned, removed, chat off) shows its own
/// message as before, with no Retry, because trying again would only be refused again.
void showSendFailure(BuildContext context, Object error, {VoidCallback? onRetry}) {
  final messenger = ScaffoldMessenger.of(context);
  if (isNetworkError(error) && onRetry != null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(kMessageNotSentMessage),
        action: SnackBarAction(label: 'Retry', onPressed: onRetry),
      ),
    );
    return;
  }
  messenger.showSnackBar(SnackBar(content: Text(friendlyError(error))));
}
