import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabalive/core/utils/errors.dart';
import 'package:sabalive/core/utils/send_failure.dart';
import 'package:sabalive/core/widgets/connection_banner.dart';
import 'package:sabalive/data/gift_sender.dart';
import 'package:sabalive/state/wallet_controller.dart';

void main() {
  group('ConnectionBanner', () {
    Future<void> show(WidgetTester t, {bool reconnecting = false, String? failure, String? notice}) =>
        t.pumpWidget(MaterialApp(home: Scaffold(body: ConnectionBanner(reconnecting: reconnecting, failure: failure, notice: notice))));

    testWidgets('a notice is amber, with the no-wifi icon; nothing at all when there is none', (t) async {
      await show(t);
      expect(find.byType(Container), findsNothing);
      await show(t, notice: 'Your internet is weak. Voice and video may freeze.');
      expect(find.text('Your internet is weak. Voice and video may freeze.'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(t.widget<Container>(find.byType(Container)).color, ConnectionBanner.warning);
    });

    testWidgets('reconnecting and a failure stay red and come before a notice', (t) async {
      await show(t, reconnecting: true, notice: 'Your internet is weak. Voice and video may freeze.');
      expect(find.text('Reconnecting…'), findsOneWidget);
      expect(find.text('Your internet is weak. Voice and video may freeze.'), findsNothing);
      expect(t.widget<Container>(find.byType(Container)).color, isNot(ConnectionBanner.warning));
      await show(t, failure: 'The connection ended.', reconnecting: true, notice: 'x');
      expect(find.text('The connection ended.'), findsOneWidget);
    });
  });

  group('showSendFailure', () {
    Future<void> open(WidgetTester t, Object error, {VoidCallback? onRetry}) async {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => showSendFailure(context, error, onRetry: onRetry), child: const Text('go')))),
      ));
      await t.tap(find.text('go'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600)); // the snack bar slides in
    }

    testWidgets('an internet failure says so and offers Retry, which tries again', (t) async {
      var retried = 0;
      await open(t, Exception('ClientException with SocketException: Failed host lookup'), onRetry: () => retried++);
      expect(find.text(kMessageNotSentMessage), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      await t.tap(find.text('Retry'));
      expect(retried, 1);
    });

    testWidgets('an internet failure with nothing to retry still reads as the internet', (t) async {
      await open(t, Exception('Connection reset by peer'));
      expect(find.text(kNetworkErrorMessage), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('a refusal from the server shows its own words and no Retry (trying again would be refused again)', (t) async {
      await open(t, Exception('The host turned your chat off'), onRetry: () {});
      expect(find.text('The host turned your chat off'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  });

  group('a gift whose request died on the internet', () {
    test('the balance dropped by the price: it DID go (the answer was lost)', () {
      expect(settleGift(before: 1000, minCost: 100, now: 900), GiftSettlement.charged);
      expect(settleGift(before: 1000, minCost: 100, now: 500), GiftSettlement.charged, reason: 'a gift to everyone costs more');
    });

    test('the balance did not drop: it did NOT go, and nothing was charged', () {
      expect(settleGift(before: 1000, minCost: 100, now: 1000), GiftSettlement.notCharged);
      expect(settleGift(before: 1000, minCost: 100, now: 950), GiftSettlement.notCharged, reason: 'less than the price is some other spending');
      expect(settleGift(before: 1000, minCost: 100, now: 1500), GiftSettlement.notCharged);
    });

    test('when the balance cannot be read nobody knows, and the person is told to look first', () {
      expect(settleGift(before: 1000, minCost: 100, now: null), GiftSettlement.unknown);
    });

    test('the two messages never read as a network error (they would be replaced by the generic line)', () {
      expect(isNetworkError(Exception(WalletController.giftNotSentMessage)), isFalse);
      expect(isNetworkError(Exception(WalletController.giftUnconfirmedMessage)), isFalse);
      expect(friendlyError(Exception(WalletController.giftNotSentMessage)), WalletController.giftNotSentMessage);
      expect(friendlyError(Exception(WalletController.giftUnconfirmedMessage)), WalletController.giftUnconfirmedMessage);
    });
  });
}
