/// Supported application build flavors / environments.
enum AppFlavor {
  dev('dev', 'KaritasCare Dev'),
  staging('staging', 'KaritasCare Staging'),
  prod('prod', 'KaritasCare');

  const AppFlavor(this.envName, this.appTitle);

  final String envName;
  final String appTitle;

  static AppFlavor fromString(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'staging':
        return AppFlavor.staging;
      case 'prod':
      case 'production':
        return AppFlavor.prod;
      case 'dev':
      case 'development':
      default:
        return AppFlavor.dev;
    }
  }
}

/// Environment-aware application & RS Karitas Weetabula configuration.
class AppConfig {
  const AppConfig({
    required this.flavor,
    this.useFirebaseEmulator = false,
    this.hospitalName = 'RS Karitas Weetabula',
    this.hospitalAddress =
        'Jl. Bulgur No. 1, Kec. Kota Tambolaka, Sumba Barat Daya, NTT',
    this.hospitalLatitude = -9.4281,
    this.hospitalLongitude = 119.2422,
    this.emergencyPhone = '0821-9982-6890',
    this.infoPhone = '0821-3271-4351',
    this.defaultMaxServiceRadiusKm = 15.0,
    this.defaultPharmacyRatePerKm = 3000,
    this.supabaseUrl = '',
    this.supabasePublishableKey = '',
  });

  factory AppConfig.fromEnvironment() {
    const flavorName = String.fromEnvironment('FLAVOR', defaultValue: 'dev');
    const useEmulator = bool.fromEnvironment(
      'USE_FIREBASE_EMULATOR',
      defaultValue: false,
    );
    const supabaseUrl = String.fromEnvironment(
      'SUPABASE_URL',
      defaultValue: '',
    );
    const supabasePublishableKey = String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
      defaultValue: '',
    );
    return AppConfig(
      flavor: AppFlavor.fromString(flavorName),
      useFirebaseEmulator: useEmulator,
      supabaseUrl: supabaseUrl,
      supabasePublishableKey: supabasePublishableKey,
    );
  }

  static const AppConfig dev = AppConfig(
    flavor: AppFlavor.dev,
    useFirebaseEmulator: true,
  );

  static const AppConfig staging = AppConfig(
    flavor: AppFlavor.staging,
    useFirebaseEmulator: false,
  );

  static const AppConfig prod = AppConfig(
    flavor: AppFlavor.prod,
    useFirebaseEmulator: false,
  );

  final AppFlavor flavor;
  final bool useFirebaseEmulator;
  final String hospitalName;
  final String hospitalAddress;
  final double hospitalLatitude;
  final double hospitalLongitude;
  final String emergencyPhone;
  final String infoPhone;
  final double defaultMaxServiceRadiusKm;
  final int defaultPharmacyRatePerKm;
  final String supabaseUrl;
  final String supabasePublishableKey;

  bool get isDev => flavor == AppFlavor.dev;
  bool get isProd => flavor == AppFlavor.prod;
  String get firebaseEnvironmentName =>
      useFirebaseEmulator ? 'emulator' : 'live';

  static AppConfig current = AppConfig.fromEnvironment();
  static String? firebaseInitializationError;
}
