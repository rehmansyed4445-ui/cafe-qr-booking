class PaymentResult {
  final bool success;
  final String transactionId;
  final String? error;
  const PaymentResult(this.success, this.transactionId, [this.error]);
}

class MockPaymentService {
  /// DEMO CONTROL: long-press the "Pay now" tile in the review sheet to arm
  /// a one-shot decline. Resets after firing, so the retry succeeds —
  /// lets you demonstrate the failure path live without a settings screen.
  static bool failNextPayment = false;

  Future<PaymentResult> payDeposit(double amount) async {
    await Future.delayed(const Duration(seconds: 2));
    if (failNextPayment) {
      failNextPayment = false; // one-shot: the retry goes through
      return const PaymentResult(false, '', 'Card declined by issuer (demo).');
    }
    return PaymentResult(
      true,
      'mock_tx_${DateTime.now().millisecondsSinceEpoch}',
    );
  }
}
