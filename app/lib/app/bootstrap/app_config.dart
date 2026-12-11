class AppConfig {
  const AppConfig._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const mapTilerApiKey = String.fromEnvironment('MAPTILER_API_KEY');
  // Dominio su Cloudflare che ridimensiona le foto (/cdn-cgi/image).
  // Vuoto = foto originali (es. in locale).
  static const imageCdn = String.fromEnvironment('IMAGE_CDN');

  static bool get hasSupabaseConfig =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  static bool get hasMapTilerConfig => mapTilerApiKey.isNotEmpty;
}
