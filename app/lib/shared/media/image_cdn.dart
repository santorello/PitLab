import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../app/bootstrap/app_config.dart';

// ponytail: quattro taglie fisse = più cache hit e meno trasformazioni Cloudflare
// (5.000 uniche/mese gratis). Aggiungerne solo se una vista ne ha bisogno.
const _sizes = [160, 480, 960, 1280];

/// URL ridimensionato da Cloudflare Images per le foto del nostro storage.
/// [physicalWidth] = larghezza mostrata × devicePixelRatio.
/// Restituisce [url] invariato se IMAGE_CDN è vuoto, se la foto non è nel
/// nostro bucket pubblico (siti terzi: Cloudflare accetta solo Supabase come
/// origine) o se serve più di 1280 px.
String thumbUrl(String url, double physicalWidth) => thumbUrlFor(
  url,
  physicalWidth,
  cdn: AppConfig.imageCdn,
  supabaseUrl: AppConfig.supabaseUrl,
);

@visibleForTesting
String thumbUrlFor(
  String url,
  double physicalWidth, {
  required String cdn,
  required String supabaseUrl,
}) {
  if (cdn.isEmpty ||
      supabaseUrl.isEmpty ||
      !url.startsWith('$supabaseUrl/storage/v1/object/public/')) {
    return url;
  }
  for (final size in _sizes) {
    if (size >= physicalWidth) {
      // webp esplicito: Flutter lo decodifica ovunque, AVIF no.
      return '$cdn/cdn-cgi/image/width=$size,quality=70,format=webp/$url';
    }
  }
  return url;
}

/// URL pubblico di un file del bucket `media` (stesso formato di getPublicUrl).
String mediaPublicUrl(String storagePath) =>
    '${AppConfig.supabaseUrl}/storage/v1/object/public/media/$storagePath';

/// Larghezza da chiedere per riempire un riquadro [w]×[h] con BoxFit.cover.
/// ponytail: assume foto fino al 3:2 orizzontale; piu' allungate in riquadri
/// stretti escono un po' morbide.
double coverWidth(double w, double h) => math.max(w, h * 1.5);
