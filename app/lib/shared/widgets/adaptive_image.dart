import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pitlap_app/app/bootstrap/error_reporting.dart';
import 'package:flutter/material.dart';

import '../media/image_cdn.dart';
import '../utils/local_image_data_url.dart';

class AdaptiveImage extends StatelessWidget {
  const AdaptiveImage({
    required this.source,
    required this.fit,
    required this.fallback,
    this.width,
    this.height,
    this.thumbWidth,
    super.key,
  });

  final String? source;
  final BoxFit fit;
  final Widget fallback;
  final double? width;
  final double? height;

  /// Larghezza mostrata (px logici). Se indicata, le foto del nostro storage
  /// arrivano gia' ridimensionate da Cloudflare e si decodificano a quella
  /// misura: miniature leggere invece del file da 1600 px.
  final double? thumbWidth;

  @override
  Widget build(BuildContext context) {
    final resolved = source?.trim();
    if (resolved == null || resolved.isEmpty) {
      return fallback;
    }
    if (isLocalImageDataUrlTooLarge(resolved)) {
      return fallback;
    }

    final bytes = _tryDecodeDataUrl(resolved);
    if (bytes != null) {
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        cacheWidth: 1200,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    final w = thumbWidth;
    final physical = (w == null || !w.isFinite || w <= 0)
        ? null
        : w * MediaQuery.devicePixelRatioOf(context);
    return Image.network(
      physical == null ? resolved : thumbUrl(resolved, physical),
      width: width,
      height: height,
      fit: fit,
      // Le copertine ospitate su siti terzi (schede "segnalate dalla community")
      // non mandano header CORS: su web il fetch dei byte fallisce e la card
      // resta grigia. Con fallback Flutter ripiega su un tag <img>, che i
      // browser mostrano senza CORS. Su mobile non cambia nulla.
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      cacheWidth: physical == null ? 1200 : math.min(physical.ceil(), 1200),
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => fallback,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) {
          return child;
        }
        return AnimatedOpacity(
          opacity: frame == null ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: child,
        );
      },
    );
  }

  static Uint8List? _tryDecodeDataUrl(String value) {
    final commaIndex = value.indexOf(',');
    if (!value.startsWith('data:image') || commaIndex < 0) {
      return null;
    }

    try {
      return base64Decode(value.substring(commaIndex + 1));
    } catch (e, st) {
      AppErrorReporter.report(e, st, context: 'adaptive_image');
      return null;
    }
  }
}
