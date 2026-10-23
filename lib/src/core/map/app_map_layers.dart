import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';
import 'map_config.dart';

/// طبقة البلاطات الموحّدة لكل خرائط التطبيق (المزوّد من [MapConfig]).
class AppTileLayer extends StatelessWidget {
  const AppTileLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final tiles = TileLayer(
      urlTemplate: MapConfig.tileUrl,
      // دقة عالية فقط لمزوّد يقدّم بلاطات @2x عبر {r}؛ محاكاتها تضاعف الطلبات
      // أربع مرات وتخالف سياسة خوادم OSM.
      retinaMode: MapConfig.tileUrl.contains('{r}') &&
          RetinaMode.isHighDensity(context),
      maxNativeZoom: 19,
      userAgentPackageName: MapConfig.packageName,
    );
    // مرشّح لون واحد على الطبقة كلها بدل مرشّح لكل بلاطة (عشرات الطبقات
    // المركّبة أثناء السحب والتكبير): رسم أخفّ وتمرير أنعم.
    return MapConfig.themeTint
        ? ColorFiltered(colorFilter: _themeFilter, child: tiles)
        : tiles;
  }

  /// يلوّن بلاطات OSM بألوان غيث (درجتان: كحلي للنصوص والخطوط، وأبيض مائل
  /// للأزرق للأرضية) مع إبقاء قليل من اللون الأصلي لتمييز الحدائق والطرق
  /// الرئيسية. يُطبَّق على البلاطات فقط، فلا تتأثّر العلامات والمسار.
  static final _themeFilter = ColorFilter.matrix(
    _duotone(
      dark: const Color(0xFF163F6B),
      light: const Color(0xFFF6FAFE),
      keep: 0.22,
      gain: 1.05,
    ),
  );

  /// مصفوفة 5×4: out = keep·الأصل + (1−keep)·(dark + (light−dark)·gain·الإضاءة).
  static List<double> _duotone({
    required Color dark,
    required Color light,
    required double keep,
    required double gain,
  }) {
    const lum = [0.2126, 0.7152, 0.0722];
    final d = [dark.r, dark.g, dark.b];
    final l = [light.r, light.g, light.b];
    return [
      for (var c = 0; c < 3; c++) ...[
        for (var k = 0; k < 3; k++)
          (c == k ? keep : 0) + (1 - keep) * (l[c] - d[c]) * gain * lum[k],
        0,
        (1 - keep) * d[c] * 255,
      ],
      0, 0, 0, 1, 0,
    ];
  }
}

/// إسناد الخريطة (شرط في ترخيص OpenStreetMap ومزوّد البلاطات).
/// يوضع آخر عنصر في `children` لـ FlutterMap، أو فوق الخريطة في Stack.
/// [alignment] و [padding] لإبعاده عن أي ورقة أو بطاقة تغطّي طرف الخريطة.
class AppMapAttribution extends StatelessWidget {
  const AppMapAttribution({
    super.key,
    this.alignment = Alignment.bottomLeft,
    this.padding = const EdgeInsets.all(6),
  });

  final Alignment alignment;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Padding(
        padding: padding,
        child: GestureDetector(
          onTap: () => launchUrl(
            Uri.parse(MapConfig.attributionUrl),
            mode: LaunchMode.externalApplication,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                MapConfig.attribution,
                style: TextStyle(fontSize: 9, color: AppColors.textSecondary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
