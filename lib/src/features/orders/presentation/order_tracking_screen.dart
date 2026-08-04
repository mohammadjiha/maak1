import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/order.dart';
import 'chat_screen.dart';

// إعداد الإشعارات المحلية
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
bool _notificationsInitialized = false;

class OrderTrackingScreen extends ConsumerStatefulWidget {
  const OrderTrackingScreen({super.key, required this.order});

  final Order order;

  @override
  ConsumerState<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends ConsumerState<OrderTrackingScreen> with SingleTickerProviderStateMixin {
  late LatLng _customerLocation;
  late LatLng _stationLocation;
  late LatLng _driverLocation;
  
  Timer? _timer;
  late MapController _mapController;
  
  int _simulationStep = 0;
  final int _totalSimulationSteps = 100; // خطوات محاكاة الطريق
  bool _driverArrived = false;

  @override
  void initState() {
    super.initState();
    _initNotifications();
    _mapController = MapController();
    
    // إعداد المواقع
    _customerLocation = LatLng(widget.order.latitude ?? 31.9539, widget.order.longitude ?? 35.9106);
    _stationLocation = LatLng(widget.order.stationLat ?? 31.96, widget.order.stationLng ?? 35.92);
    _driverLocation = LatLng(widget.order.driverLat ?? _stationLocation.latitude, widget.order.driverLng ?? _stationLocation.longitude);

    // بدء محاكاة التتبع اللحظي (في الواقع سيتم الاعتماد على Stream من Firebase)
    _startSimulation();
  }

  Future<void> _initNotifications() async {
    if (_notificationsInitialized) return;
    
    const AndroidInitializationSettings initializationSettingsAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings initializationSettingsIOS = DarwinInitializationSettings();
    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );
    
    await flutterLocalNotificationsPlugin.initialize(initializationSettings);
    
    // طلب صلاحية الإشعارات لأندرويد 13+
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
        
    _notificationsInitialized = true;
  }

  void _startSimulation() {
    // تحديث مكان السائق كل 500 مللي ثانية للتجربة
    _timer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (_simulationStep >= _totalSimulationSteps) {
        timer.cancel();
        if (!_driverArrived) {
          _driverArrived = true;
          _showArrivalNotification();
          setState(() {});
        }
        return;
      }

      setState(() {
        _simulationStep++;
        // حساب نقطة السائق الجديدة عبر تقاطع خطي (Linear Interpolation)
        final double fraction = _simulationStep / _totalSimulationSteps;
        final lat = _stationLocation.latitude + (_customerLocation.latitude - _stationLocation.latitude) * fraction;
        final lng = _stationLocation.longitude + (_customerLocation.longitude - _stationLocation.longitude) * fraction;
        _driverLocation = LatLng(lat, lng);
      });
    });
  }

  Future<void> _showArrivalNotification() async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'order_tracking_channel', 'Order Tracking',
      importance: Importance.max,
      priority: Priority.high,
      showWhen: true,
      playSound: true,
      enableVibration: true,
    );
    const NotificationDetails platformChannelSpecifics = NotificationDetails(android: androidPlatformChannelSpecifics);
    await flutterLocalNotificationsPlugin.show(
      0,
      'وصول السائق!',
      'سائق تطبيق Ma\'ak (${widget.order.driverName}) وصل إلى موقعك.',
      platformChannelSpecifics,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _fitMap() {
    final bounds = LatLngBounds.fromPoints([_customerLocation, _stationLocation, _driverLocation]);
    _mapController.fitCamera(CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(50.0)));
  }

  @override
  Widget build(BuildContext context) {
    // تنسيق الـ ID
    final shortId = widget.order.id.length > 5
        ? widget.order.id.substring(widget.order.id.length - 5).toUpperCase()
        : widget.order.id.toUpperCase();
    final displayId = '#MW-$shortId';

    // تحديد حالة الطلب للـ Stepper بناءً على المحاكاة
    int currentStep = 1; // 0: تم الاستلام, 1: قيد التجهيز
    if (_simulationStep > 10) currentStep = 2; // خرجت السيارة
    if (_simulationStep > 30) currentStep = 3; // في الطريق
    if (_driverArrived) currentStep = 4; // تم التوصيل

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('تتبع الطلب'),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          // الخريطة
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _driverLocation,
              initialZoom: 13.0,
              onMapReady: _fitMap,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.maak',
              ),
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [_stationLocation, _customerLocation],
                    color: AppColors.primary,
                    strokeWidth: 3,
                  ),
                ],
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _stationLocation,
                    width: 36,
                    height: 36,
                    child: const _MapIcon(icon: Icons.water_drop, color: AppColors.primaryDark),
                  ),
                  Marker(
                    point: _customerLocation,
                    width: 36,
                    height: 36,
                    child: const _MapIcon(icon: Icons.home, color: AppColors.navy),
                  ),
                  Marker(
                    point: _driverLocation,
                    width: 48,
                    height: 48,
                    child: const _MapIcon(icon: Icons.local_shipping, color: AppColors.primary, isLarge: true),
                  ),
                ],
              ),
            ],
          ),
          
          // هيدر ملخص فوق الخريطة
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4)),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _driverArrived ? 'تم الوصول' : 'في الطريق',
                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(displayId, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            _driverArrived ? 'وصل السائق' : 'يصل خلال ${18 - (_simulationStep * 18 ~/ 100)} دقيقة',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.access_time, size: 14, color: AppColors.textSecondary),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          
          // البطاقة السفلية (Draggable)
          DraggableScrollableSheet(
            initialChildSize: 0.45,
            minChildSize: 0.25,
            maxChildSize: 0.7,
            builder: (context, scrollController) {
              return Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: [
                    BoxShadow(color: Colors.black12, blurRadius: 10, spreadRadius: 0),
                  ],
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(20),
                  children: [
                    // Handle
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    
                    const Text(
                      'حالة الطلب',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 16),
                    
                    // Stepper
                    _TrackingStepper(currentStep: currentStep),
                    
                    const SizedBox(height: 24),
                    
                    // Driver Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: AppColors.border,
                                backgroundImage: widget.order.driverImageUrl != null && widget.order.driverImageUrl!.isNotEmpty
                                    ? NetworkImage(widget.order.driverImageUrl!)
                                    : null,
                                child: widget.order.driverImageUrl == null || widget.order.driverImageUrl!.isEmpty
                                    ? const Icon(Icons.person, color: AppColors.textSecondary)
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.order.driverName ?? 'سائق Ma\'ak',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        const Icon(Icons.water_drop, size: 12, color: AppColors.textSecondary),
                                        const SizedBox(width: 2),
                                        Text(
                                          widget.order.stationName,
                                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.order.driverCarType ?? '',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      widget.order.driverRating?.toString() ?? '5.0',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                    const Icon(Icons.star, color: Colors.amber, size: 14),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (context) => ChatScreen(order: widget.order),
                                      ),
                                    );
                                  },
                                  icon: const Icon(Icons.chat_bubble_outline, color: AppColors.primaryDark),
                                  label: const Text('دردشة', style: TextStyle(color: AppColors.primaryDark)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary.withOpacity(0.1),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () async {
                                    final phone = widget.order.driverPhone;
                                    if (phone != null && phone.isNotEmpty) {
                                      final uri = Uri.parse('tel:$phone');
                                      if (await canLaunchUrl(uri)) {
                                        await launchUrl(uri);
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.call, color: Colors.white),
                                  label: const Text('اتصال', style: TextStyle(color: Colors.white)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.navy,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    // Order Details Expandable
                    Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        title: const Text('تفاصيل الطلب', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text('${widget.order.itemCount} قطع • الإجمالي ${widget.order.total.toStringAsFixed(2)} د.أ'),
                        collapsedBackgroundColor: AppColors.background,
                        backgroundColor: AppColors.background,
                        collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        childrenPadding: const EdgeInsets.all(16),
                        children: widget.order.items.map((item) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('${item.quantity}x ${item.name}'),
                                Text('${item.total.toStringAsFixed(2)} د.أ'),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          
          // زر العودة فوق الشيت
          Positioned(
            right: 16,
            bottom: MediaQuery.of(context).size.height * 0.45 + 16,
            child: FloatingActionButton(
              mini: true,
              backgroundColor: Colors.white,
              child: const Icon(Icons.my_location, color: AppColors.textPrimary),
              onPressed: _fitMap,
            ),
          ),
        ],
      ),
    );
  }
}

class _MapIcon extends StatelessWidget {
  const _MapIcon({required this.icon, required this.color, this.isLarge = false});
  final IconData icon;
  final Color color;
  final bool isLarge;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: Icon(icon, color: Colors.white, size: isLarge ? 24 : 18),
    );
  }
}

class _TrackingStepper extends StatelessWidget {
  const _TrackingStepper({required this.currentStep});
  final int currentStep;

  @override
  Widget build(BuildContext context) {
    final steps = ['تم\nالاستلام', 'قيد\nالتجهيز', 'خرجت\nالسيارة', 'في\nالطريق', 'تم\nالتوصيل'];
    final icons = [Icons.receipt_long, Icons.inventory_2_outlined, Icons.local_shipping_outlined, Icons.route, Icons.home_outlined];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(steps.length, (index) {
        final isActive = index <= currentStep;
        final isLast = index == steps.length - 1;
        
        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Container(height: 2, color: index == 0 ? Colors.transparent : (isActive ? AppColors.primary : AppColors.border))),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.primary : Colors.white,
                      border: Border.all(color: isActive ? AppColors.primary : AppColors.border, width: 2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isActive ? Icons.check : icons[index],
                      size: 14,
                      color: isActive ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                  Expanded(child: Container(height: 2, color: isLast ? Colors.transparent : (index < currentStep ? AppColors.primary : AppColors.border))),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                steps[index],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  color: isActive ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
