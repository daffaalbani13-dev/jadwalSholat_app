import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'services/prayer_service.dart';
import 'services/notification_service.dart';
import 'settings_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID', null);
  await NotificationService.initialize();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Islam+',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0A0A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF1E88E5),
          secondary: Color(0xFF1565C0),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.all(const Color(0xFF1E88E5)),
          trackColor: WidgetStateProperty.all(Colors.grey.shade700),
        ),
        sliderTheme: const SliderThemeData(
          activeTrackColor: Color(0xFF1E88E5),
          thumbColor: Color(0xFF1E88E5),
        ),
        textTheme: const TextTheme(
          bodyMedium: TextStyle(
            fontFamily: 'Poppins',
            color: Colors.white,
          ),
        ),
      ),
      home: const PrayerHomePage(),
    );
  }
}

class PrayerHomePage extends StatefulWidget {
  const PrayerHomePage({super.key});

  @override
  State<PrayerHomePage> createState() => _PrayerHomePageState();
}

class _PrayerHomePageState extends State<PrayerHomePage> {
  List<DateTime> _prayerTimes = [];
  String _nextPrayer = '';
  String _timeUntilNext = '';
  bool _isLoading = true;

  final Map<String, bool> _notificationToggles = {
    'Fajr': true,
    'Dhuhr': true,
    'Asr': true,
    'Maghrib': true,
    'Isha': true,
  };

  @override
  void initState() {
    super.initState();
    _loadPrayerData();
    _scheduleNotifications();
  }

  Future<void> _loadPrayerData() async {
    setState(() => _isLoading = true);
    try {
      final prayerTimes = await PrayerService.getTodaysPrayerTimes();
      final nextPrayer = await PrayerService.getNextPrayerName();
      final timeUntilNext = await PrayerService.getTimeUntilNextPrayer();
      setState(() {
        _prayerTimes = prayerTimes;
        _nextPrayer = nextPrayer;
        _timeUntilNext = timeUntilNext;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      debugPrint('Error loading prayer data: $e');
    }
  }

  Future<void> _scheduleNotifications() async {
    await NotificationService.scheduleAllPrayerNotifications();
  }

  void _toggleNotification(String prayerName, bool value) async {
    setState(() => _notificationToggles[prayerName] = value);
    if (value) {
      await NotificationService.schedulePrayerNotification(prayerName);
    } else {
      await NotificationService.cancelPrayerNotification(prayerName);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jadwal Sholat 🤲'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.white),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsPage()),
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF1E88E5)),
            )
          : _buildMainView(),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF1E88E5),
        onPressed: _loadPrayerData,
        child: const Icon(Icons.refresh, color: Colors.white),
      ),
    );
  }

  Widget _buildMainView() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text(
            'Pengingat Sholat Hari Ini',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(DateTime.now()),
            style: const TextStyle(color: Colors.grey, fontSize: 15),
          ),
          const SizedBox(height: 25),

          // Next Prayer Card (Glass Effect)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white.withAlpha((0.05 * 255).round()),
                  Colors.white.withAlpha((0.02 * 255).round()),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withAlpha((0.08 * 255).round())),
              boxShadow: [
                BoxShadow(
                  color: Colors.blueAccent.withAlpha((0.2 * 255).round()),
                  blurRadius: 25,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Column(
              children: [
                const Text(
                  'Ibadah Selanjutnya',
                  style: TextStyle(color: Colors.grey, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Text(
                  _nextPrayer,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _timeUntilNext,
                  style: const TextStyle(color: Colors.grey, fontSize: 14),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // List of prayer times
          Expanded(
            child: ListView.builder(
              itemCount: 5,
              itemBuilder: (context, index) {
                final names = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
                final name = names[index];
                final time =
                    _prayerTimes.length > index ? _prayerTimes[index] : null;
                final isNext = _nextPrayer.contains(name);

                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  decoration: BoxDecoration(
          color: isNext
            ? const Color(0xFF1E88E5).withAlpha((0.1 * 255).round())
            : Colors.white.withAlpha((0.05 * 255).round()),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
            color: isNext
              ? const Color(0xFF1E88E5)
              : Colors.white.withAlpha((0.1 * 255).round()),
                      width: isNext ? 1.8 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Nama dan waktu
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: isNext
                                  ? const Color(0xFF1E88E5)
                                  : Colors.white,
                            ),
                          ),
                          Text(
                            time != null
                                ? DateFormat('HH:mm').format(time)
                                : '--:--',
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),

                      // Switch Notifikasi
                      Switch(
                        value: _notificationToggles[name] ?? false,
                        onChanged: (v) => _toggleNotification(name, v),
                        activeThumbColor: const Color(0xFF1E88E5),
                        inactiveTrackColor: Colors.grey.shade700,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
