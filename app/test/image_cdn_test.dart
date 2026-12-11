import 'package:flutter_test/flutter_test.dart';
import 'package:pitlap_app/shared/media/image_cdn.dart';
import 'package:pitlap_app/shared/models/track_list_item.dart';

void main() {
  const sb = 'https://abc.supabase.co';
  const ours = '$sb/storage/v1/object/public/media/u/tracks/a.jpg';
  String t(String url, double w, {String cdn = 'https://pitlap.app'}) =>
      thumbUrlFor(url, w, cdn: cdn, supabaseUrl: sb);

  test('foto nostra: taglia arrotondata in su alla fissa piu vicina', () {
    expect(
      t(ours, 100),
      'https://pitlap.app/cdn-cgi/image/width=160,quality=70,format=webp/$ours',
    );
    expect(t(ours, 161), contains('width=480,'));
    expect(t(ours, 960), contains('width=960,'));
  });

  test('restano originali: oltre 1280 px, siti terzi, CDN non configurato', () {
    expect(t(ours, 1200), contains('width=1280,'));
    expect(t(ours, 1281), ours);
    expect(
      t('https://esterno.it/foto.jpg', 100),
      'https://esterno.it/foto.jpg',
    );
    expect(
      t('https://xyz.supabase.co/storage/v1/object/public/a.jpg', 100),
      'https://xyz.supabase.co/storage/v1/object/public/a.jpg',
    );
    expect(t(ours, 100, cdn: ''), ours);
  });

  test('elenco piste: copertina, altrimenti prima foto della galleria', () {
    TrackListItem item(Map<String, dynamic> extra) =>
        TrackListItem.fromMap({'id': 'x', ...extra});
    expect(
      item({
        'image_url': 'https://c.jpg',
        'first_photo': [
          {'storage_path': 'u/a.jpg'},
        ],
      }).imageUrl,
      'https://c.jpg',
    );
    expect(
      item({
        'image_url': ' ',
        'first_photo': [
          {'storage_path': 'u/a.jpg'},
        ],
        'track_media': [
          {'count': 6},
        ],
      }).imageUrl,
      endsWith('/storage/v1/object/public/media/u/a.jpg'),
    );
    expect(item({'first_photo': []}).imageUrl, isNull);
    expect(
      item({
        'track_media': [
          {'count': 6},
        ],
      }).photoCount,
      6,
    );
  });
}
