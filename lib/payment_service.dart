class PaymentResult {
  final bool success;
  final String transactionId;
  final String? error;
  const PaymentResult(this.success, this.transactionId, [this.error]);
}

class MockPaymentService {
  Future<PaymentResult> payDeposit(
    double amount, {
    bool simulateFailure = false,
  }) async {
    await Future.delayed(const Duration(seconds: 2));
    if (simulateFailure) {
      return const PaymentResult(false, '', 'Card declined by issuer.');
    }
    return PaymentResult(
      true,
      'mock_tx_${DateTime.now().millisecondsSinceEpoch}',
    );
  }
}
