import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mpsc_combine_ai/services/play_billing_service.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';

class PlayCourseOffer extends StatefulWidget {
  const PlayCourseOffer({super.key, this.onVerified, this.service});

  final VoidCallback? onVerified;
  final PlayBillingService? service;

  @override
  State<PlayCourseOffer> createState() => _PlayCourseOfferState();
}

class _PlayCourseOfferState extends State<PlayCourseOffer> {
  late final PlayBillingService _service = widget.service ?? playBillingService;
  late int _verifiedCount;

  @override
  void initState() {
    super.initState();
    _verifiedCount = _service.verifiedCount;
    _service.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _service.loadProduct();
    });
  }

  void _changed() {
    final count = _service.verifiedCount;
    if (count > _verifiedCount) {
      widget.onVerified?.call();
    }
    _verifiedCount = count;
  }

  @override
  void dispose() {
    _service.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _service,
      builder: (context, _) {
        final product = _service.product;
        final price = product == null ? '' : ' · ${_displayPrice(product)}';
        final unavailable = !_service.loading && product == null;
        final message =
            _service.message ?? (unavailable ? kPlayUnavailableMessage : null);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed:
                    _service.busy || _service.purchasePending || product == null
                    ? null
                    : _service.buy,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.orange,
                  foregroundColor: AppColors.navyDark,
                  minimumSize: const Size.fromHeight(48),
                ),
                child: CourseText(
                  'आत्ताच जॉईन करा$price',
                  english: 'Enroll Now$price',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            TextButton(
              onPressed: _service.busy ? null : _service.restore,
              child: const CourseText(
                'आधी खरेदी केली? रिस्टोअर करा',
                english: 'Restore purchase',
              ),
            ),
            if (_service.loading) const LinearProgressIndicator(),
            if (message != null)
              CourseText(
                message,
                english: message == kPlayUnavailableMessage
                    ? 'This purchase is unavailable. Please try again later.'
                    : message == kPlayPendingMessage
                    ? 'Your purchase is pending. Restore to check its status.'
                    : message == kPlayNoCallbackMessage
                    ? 'No purchase update received. Restore or try again.'
                    : '',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            if (unavailable && message != kPlayUnavailableMessage)
              CourseText(
                kPlayUnavailableMessage,
                english:
                    'This purchase is unavailable. Please try again later.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            if (unavailable && _service.supported)
              TextButton(
                onPressed: _service.busy ? null : _service.loadProduct,
                child: const CourseText('पुन्हा प्रयत्न करा', english: 'Retry'),
              ),
          ],
        );
      },
    );
  }
}

String _displayPrice(ProductDetails product) {
  if (product.currencyCode == 'INR' &&
      product.rawPrice.isFinite &&
      product.rawPrice == product.rawPrice.truncateToDouble()) {
    return product.price.replaceFirst(RegExp(r'\.00(?=\s*(?:₹|INR)?\s*$)'), '');
  }
  return product.price;
}
