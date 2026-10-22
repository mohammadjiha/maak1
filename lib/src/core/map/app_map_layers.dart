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
    return TileLayer(
      urlTemplate: MapConfig.tileUrl,
      // دقة عالية فقط لمزوّد يقدّم بلاطات @2x عبر {r}؛ محاكاتها تضاعف الطلبات
      // أربع مرات وتخالف سياسة خوادم OSM.
      retinaMode: MapConfig.tileUrl.contains('{r}') &&
          RetinaMode.isHighDensity(context),
      maxNativeZoom: 19,
      userAgentPackageName: MapConfig.packageName,
    );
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
