import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'services/prayer_service.dart';
import 'services/notification_service.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _notificationsEnabled = true;
  int _reminderMinutes = 15;
  String _currentLocation = 'Belum diatur';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final notificationsEnabled =
        await NotificationService.areNotificationsEnabled();
    final reminderMinutes = await NotificationService.getReminderMinutes();

    setState(() {
      _notificationsEnabled = notificationsEnabled;
      _reminderMinutes = reminderMinutes;
      _isLoading = false;
    });
  }

  Future<void> _updateNotifications(bool enabled) async {
    setState(() => _notificationsEnabled = enabled);
    await NotificationService.setNotificationsEnabled(enabled);
  }

  Future<void> _updateReminderMinutes(int minutes) async {
    setState(() => _reminderMinutes = minutes);
    await NotificationService.setReminderMinutes(minutes);
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isLoading = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showError('Izin lokasi ditolak');
          setState(() => _isLoading = false);
          return;
        }
      }
      final position = await Geolocator.getCurrentPosition();
      await PrayerService.storeLocation(position.latitude, position.longitude);
      setState(() {
        _currentLocation =
            '${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}';
        _isLoading = false;
      });
      _showSuccess('Lokasi berhasil diperbarui');
    } catch (e) {
      _showError('Gagal mendapatkan lokasi: $e');
      setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.blueAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF1E88E5)))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _sectionTitle('🔔 Notifikasi'),
                _glassCard(
                  child: SwitchListTile(
                    title: const Text(
                      'Aktifkan Notifikasi Sholat',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      'Terima pengingat sebelum waktu sholat',
                      style: TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                    value: _notificationsEnabled,
                    onChanged: _updateNotifications,
                      // activeThumbColor: const Color(0xFF1E88E5),
                  ),
                ),
                const SizedBox(height: 20),
                _glassCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Waktu Pengingat',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w500)),
                        const SizedBox(height: 8),
                        Text(
                          '$_reminderMinutes menit sebelum waktu sholat',
                          style: const TextStyle(color: Color(0xFF1E88E5)),
                        ),
                        Slider(
                          value: _reminderMinutes.toDouble(),
                          min: 5,
                          max: 30,
                          divisions: 5,
                            // activeThumbColor: const Color(0xFF1E88E5),
                          onChanged: (v) => _updateReminderMinutes(v.toInt()),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                _sectionTitle('📍 Lokasi'),
                _glassCard(
                  child: ListTile(
                    title: const Text('Lokasi Saat Ini',
                        style: TextStyle(color: Colors.white)),
                    subtitle: Text(
                      _currentLocation,
                      style: const TextStyle(color: Colors.grey),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh, color: Color(0xFF1E88E5)),
                      onPressed: _getCurrentLocation,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _getCurrentLocation,
                  icon: const Icon(Icons.my_location),
                  label: const Text('Perbarui Lokasi'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E88E5),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                _sectionTitle('⚙️ Metode Perhitungan'),
                _glassCard(
                  child: _buildCalculationDropdown(),
                ),
                const SizedBox(height: 40),
                _sectionTitle('🧩 Debug & Tes'),
                _buildButton(Icons.info_outline, 'Debug Info', Colors.blue,
                    _showDebugInfo),
                const SizedBox(height: 12),
                _buildButton(
                    Icons.notifications_active,
                    'Tes Notifikasi',
                    Colors.orange,
                    () => NotificationService.showTestNotification()),
              ],
            ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _glassCard({required Widget child}) {
    return Container(
        decoration: BoxDecoration(
          color: Colors.white.withAlpha((0.05 * 255).round()),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withAlpha((0.1 * 255).round())),
          boxShadow: [
            BoxShadow(
              color: Colors.blueAccent.withAlpha((0.15 * 255).round()),
              blurRadius: 12,
              spreadRadius: 1,
            ),
          ],
        ),
      child: child,
    );
  }

  Widget _buildCalculationDropdown() {
    final methods = PrayerService.getCalculationMethodNames();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: DropdownButtonFormField<int>(
        dropdownColor: const Color(0xFF121212),
          decoration: InputDecoration(
          filled: true,
          fillColor: Colors.white.withAlpha((0.05 * 255).round()),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        style: const TextStyle(color: Colors.white),
        initialValue: 6,
        items: List.generate(methods.length, (i) {
          return DropdownMenuItem(value: i, child: Text(methods[i]));
        }),
        onChanged: (v) {
          if (v != null) {
            PrayerService.setCalculationMethod(v);
            _showSuccess('Metode perhitungan diperbarui');
          }
        },
      ),
    );
  }

  Widget _buildButton(
      IconData icon, String label, Color color, VoidCallback onPressed) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Future<void> _showDebugInfo() async {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF121212),
        title: const Text('Debug Info', style: TextStyle(color: Colors.white)),
        content: FutureBuilder<String>(
          future: PrayerService.getPrayerTimesDebugInfo(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Text('Error: ${snapshot.error}',
                  style: const TextStyle(color: Colors.red));
            }
            return Text(snapshot.data ?? 'No info',
                style: const TextStyle(color: Colors.white70));
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child:
                const Text('Tutup', style: TextStyle(color: Colors.blueAccent)),
          ),
        ],
      ),
    );
  }
}
