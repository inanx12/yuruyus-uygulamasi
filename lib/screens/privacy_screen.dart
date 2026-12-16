import 'package:material_ui/material_ui.dart';

/// Gizlilik açıklaması. Health Connect, izin ekranındaki "Bu uygulama
/// verilerimi nasıl kullanıyor?" bağlantısından da bu ekranı açar.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _sections = <(IconData, String, String)>[
    (
      Icons.cloud_off_rounded,
      'Sunucumuz yok',
      'Patika\'nın bir hesabı, sunucusu, reklamı veya analitik takibi yoktur. '
          'Profilin ve yürüyüşlerin yalnızca bu telefonda saklanır. Uygulamayı '
          'silersen hepsi silinir.',
    ),
    (
      Icons.location_on_rounded,
      'Konum',
      'Konum yalnızca sen bir yürüyüş kaydederken kullanılır: rota, hız, '
          'mesafe ve eğim hesabı için. Ekran kapalıyken kayıt sürsün diye ön '
          'plan bildirimi gösterilir.',
    ),
    (
      Icons.map_rounded,
      'Harita',
      'Harita görüntüleri OpenStreetMap ve CARTO sunucularından indirilir. '
          'Bu sunucular, her harita parçası gibi, baktığın bölgeyi ve IP '
          'adresini görebilir. Rotan veya kişisel bilgin gönderilmez.',
    ),
    (
      Icons.sensors_rounded,
      'Hareket sensörü (isteğe bağlı)',
      '"Yürüyüşü algıla" açıksa, Android\'in hareket tanıma hizmeti '
          'yürümeye başladığını haber verir ve adım sayacına bakılır. Konum '
          'kullanılmaz.',
    ),
    (
      Icons.favorite_rounded,
      'Health Connect (isteğe bağlı)',
      'Bağlanırsan Patika, kaydettiğin yürüyüşlerin süresini, mesafesini, '
          'kalorisini, tırmanışını ve (izin verirsen) rotasını Health '
          'Connect\'e yazar; ana sayfada göstermek için bugünkü toplam adım '
          'sayını okur. Başka hiçbir sağlık verisi okunmaz, veriler '
          'telefondan çıkmaz ve hiçbir amaçla paylaşılmaz. İzinleri Health '
          'Connect ayarlarından istediğin an geri alabilirsin.',
    ),
    (
      Icons.monitor_weight_rounded,
      'Profil bilgilerin',
      'Boy, kilo, yaş ve cinsiyet yalnızca kalori hesabı için kullanılır ve '
          'telefonda kalır.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Gizlilik')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text(
            'Kısaca: verilerin senin. Patika onları telefonundan dışarı '
            'göndermez.',
            style: t.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          for (final (icon, title, body) in _sections)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: t.colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            body,
                            style: t.textTheme.bodyMedium?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'Soru ve önerilerin için: github.com/inanx12/yuruyus-uygulamasi',
            style: t.textTheme.bodySmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
