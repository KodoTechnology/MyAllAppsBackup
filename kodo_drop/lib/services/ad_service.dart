import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  AdService._();

  static final AdService instance = AdService._();
  static const _interstitialAdUnitId = kDebugMode
      ? 'ca-app-pub-3940256099942544/1033173712'
      : 'ca-app-pub-8883216754485619/7912736184';

  InterstitialAd? _interstitialAd;
  Timer? _loadRetryTimer;
  bool _initialized = false;
  bool _isLoading = false;
  bool _isShowing = false;
  int _loadRetryAttempt = 0;

  Future<void> initialize() async {
    if (!Platform.isAndroid || _initialized) return;

    try {
      await MobileAds.instance.initialize();
      _initialized = true;
      _loadInterstitial();
    } on PlatformException catch (error) {
      debugPrint('AdMob initialization failed: ${error.message}');
    } on MissingPluginException catch (error) {
      debugPrint('AdMob is unavailable: ${error.message}');
    }
  }

  Future<void> showInterstitial() async {
    final ad = _interstitialAd;
    if (!_initialized || ad == null || _isShowing) return;

    _interstitialAd = null;
    _isShowing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdDismissedFullScreenContent: _finishShowing,
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Interstitial failed to show: ${error.message}');
        _finishShowing(ad);
      },
    );

    try {
      await ad.show();
    } on PlatformException catch (error) {
      debugPrint('Interstitial failed to show: ${error.message}');
      _finishShowing(ad);
    }
  }

  void _loadInterstitial() {
    if (!_initialized || _isLoading || _interstitialAd != null) return;
    _isLoading = true;

    InterstitialAd.load(
      adUnitId: _interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoading = false;
          _loadRetryAttempt = 0;
          _loadRetryTimer?.cancel();
          _loadRetryTimer = null;
          _interstitialAd = ad;
        },
        onAdFailedToLoad: (error) {
          _isLoading = false;
          debugPrint('Interstitial failed to load: ${error.message}');
          _scheduleLoadRetry();
        },
      ),
    );
  }

  void _scheduleLoadRetry() {
    _loadRetryTimer?.cancel();
    final retryDelay = Duration(seconds: 30 * (1 << _loadRetryAttempt));
    if (_loadRetryAttempt < 4) _loadRetryAttempt++;
    _loadRetryTimer = Timer(retryDelay, () {
      _loadRetryTimer = null;
      _loadInterstitial();
    });
  }

  void _finishShowing(InterstitialAd ad) {
    if (!_isShowing) return;
    ad.dispose();
    _isShowing = false;
    _loadInterstitial();
  }
}
