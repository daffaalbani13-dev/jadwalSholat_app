import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;

class PrayerService {
  static const String _latitudeKey = 'latitude';
  static const String _longitudeKey = 'longitude';
  static const String _calculationMethodKey = 'calculation_method';

  static bool _timezonesInitialized = false;

  static Future<void> _ensureTimezonesInitialized() async {
    if (!_timezonesInitialized) {
      tz_data.initializeTimeZones();
      // 🔥 Tambahkan baris ini
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
      _timezonesInitialized = true;
    }
  }

  static Future<PrayerTimes?> getPrayerTimes({
    Coordinates? coordinates,
    DateTime? date,
  }) async {
    try {
      await _ensureTimezonesInitialized();

      final coords = coordinates ?? await getStoredCoordinates();
      if (coords == null) return null;

      final calculationMethod = await _getCalculationMethod();
      final params = calculationMethod ?? CalculationMethod.muslimWorldLeague();

      // Use current date if not provided, but ensure it's in local timezone
      final targetDate = date ?? DateTime.now();

      final prayerTimes = PrayerTimes(
        coordinates: coords,
        date: targetDate,
        calculationParameters: params,
        precision: true,
      );

      return prayerTimes;
    } catch (e) {
      debugPrint('Error calculating prayer times: $e');
      return null;
    }
  }

  static Future<List<String>> getPrayerNames() async {
    return ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
  }

  static DateTime _convertUtcToLocal(DateTime utcTime) {
    return tz.TZDateTime.from(utcTime, tz.local);
  }

  static Future<List<DateTime>> getTodaysPrayerTimes({
    Coordinates? coordinates,
  }) async {
    final prayerTimes = await getPrayerTimes(coordinates: coordinates);
    if (prayerTimes == null) return [];

    // Convert UTC times to local timezone
    return [
      _convertUtcToLocal(prayerTimes.fajr!),
      _convertUtcToLocal(prayerTimes.dhuhr!),
      _convertUtcToLocal(prayerTimes.asr!),
      _convertUtcToLocal(prayerTimes.maghrib!),
      _convertUtcToLocal(prayerTimes.isha!),
    ].whereType<DateTime>().toList();
  }

  static Future<String> getNextPrayerName() async {
    final prayerTimes = await getPrayerTimes();
    if (prayerTimes == null) return 'Unknown';

    final now = DateTime.now();
    final prayers = {
      'Fajr': _convertUtcToLocal(prayerTimes.fajr!),
      'Dhuhr': _convertUtcToLocal(prayerTimes.dhuhr!),
      'Asr': _convertUtcToLocal(prayerTimes.asr!),
      'Maghrib': _convertUtcToLocal(prayerTimes.maghrib!),
      'Isha': _convertUtcToLocal(prayerTimes.isha!),
    };

    for (var entry in prayers.entries) {
      if (entry.value.isAfter(now)) {
        return entry.key;
      }
    }

    // If all prayers have passed, next is tomorrow's Fajr
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final tomorrowPrayerTimes = await getPrayerTimes(date: tomorrow);
    return tomorrowPrayerTimes != null ? 'Fajr (Tomorrow)' : 'Unknown';
  }

  static Future<DateTime?> getNextPrayerTime() async {
    final prayerTimes = await getPrayerTimes();
    if (prayerTimes == null) return null;

    final now = DateTime.now();
    final prayers = [
      _convertUtcToLocal(prayerTimes.fajr!),
      _convertUtcToLocal(prayerTimes.dhuhr!),
      _convertUtcToLocal(prayerTimes.asr!),
      _convertUtcToLocal(prayerTimes.maghrib!),
      _convertUtcToLocal(prayerTimes.isha!),
    ];

    for (var prayerTime in prayers) {
      if (prayerTime.isAfter(now)) {
        return prayerTime;
      }
    }

    // If all prayers have passed, next is tomorrow's Fajr
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final tomorrowPrayerTimes = await getPrayerTimes(date: tomorrow);
    return tomorrowPrayerTimes?.fajr != null
        ? _convertUtcToLocal(tomorrowPrayerTimes!.fajr!)
        : null;
  }

  static Future<String> formatPrayerTime(DateTime time) async {
    return DateFormat('HH:mm').format(time);
  }

  static Future<void> storeLocation(double latitude, double longitude) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_latitudeKey, latitude);
    await prefs.setDouble(_longitudeKey, longitude);
  }

  static Future<Coordinates?> getStoredCoordinates() async {
    final prefs = await SharedPreferences.getInstance();
    final latitude = prefs.getDouble(_latitudeKey);
    final longitude = prefs.getDouble(_longitudeKey);

    if (latitude != null && longitude != null) {
      return Coordinates(latitude, longitude);
    }

    // Try to get current location if not stored
    return await _getCurrentLocation();
  }

  static Future<Coordinates?> _getCurrentLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
  if (permission == LocationPermission.denied) {
  debugPrint('Location permission denied by user');
  return await _getFallbackCoordinates();
  }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('Location permission permanently denied');
        return await _getFallbackCoordinates();
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      if (position.accuracy > 100) {
        // If accuracy is poor (>100 meters)
    debugPrint(
      'Location accuracy is poor (${position.accuracy}m), using fallback');
        return await _getFallbackCoordinates();
      }

      await storeLocation(position.latitude, position.longitude);
      debugPrint(
          'Successfully obtained location: ${position.latitude}, ${position.longitude}');
      return Coordinates(position.latitude, position.longitude);
    } catch (e) {
      debugPrint('Error getting location: $e');
      return await _getFallbackCoordinates();
    }
  }

  static Future<Coordinates?> _getFallbackCoordinates() async {
    // Use a major city as fallback - you can customize this based on your target region
    // For now, using Mecca as a reasonable Islamic default
    const fallbackLatitude = -6.2088; // Jakarta
    const fallbackLongitude = 106.8456;

  debugPrint('Using fallback coordinates: $fallbackLatitude, $fallbackLongitude');
    await storeLocation(fallbackLatitude, fallbackLongitude);
    return Coordinates(fallbackLatitude, fallbackLongitude);
  }

  static Future<CalculationParameters?> _getCalculationMethod() async {
    final prefs = await SharedPreferences.getInstance();
    final methodIndex = prefs.getInt(_calculationMethodKey) ??
        6; // Default to Indonesian method

    switch (methodIndex) {
      case 0:
        return CalculationMethod.muslimWorldLeague();
      case 1:
        return CalculationMethod.egyptian();
      case 2:
        return CalculationMethod.karachi();
      case 3:
        return CalculationMethod.ummAlQura();
      case 4:
        return CalculationMethod.dubai();
      case 5:
        return CalculationMethod.northAmerica();
      case 6:
        return _getIndonesianMethod();
      default:
        return CalculationMethod.muslimWorldLeague();
    }
  }

  static Future<void> setCalculationMethod(int methodIndex) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_calculationMethodKey, methodIndex);
  }

  static CalculationParameters _getIndonesianMethod() {
    // Indonesian KEMENAG method parameters
    // Based on Indonesian Ministry of Religious Affairs calculation method
    return CalculationParameters(
      fajrAngle: 20.0, // 20 degrees for Fajr
      ishaAngle: 18.0, // 18 degrees for Isha
      method: 'Indonesian', // Custom method name
    )..madhab = Madhab.shafi; // Shafi madhab commonly used in Indonesia
  }

  static List<String> getCalculationMethodNames() {
    return [
      'Muslim World League',
      'Egyptian General Authority of Survey',
      'University of Karachi',
      'Umm Al-Qura University',
      'Dubai',
      'North America (ISNA)',
      'Indonesia (KEMENAG)',
    ];
  }

  static Future<bool> isPrayerTimeSoon(DateTime prayerTime,
      {int minutesBefore = 15}) async {
    final now = DateTime.now();
    final difference = prayerTime.difference(now).inMinutes;
    return difference > 0 && difference <= minutesBefore;
  }

  static Future<String> getTimeUntilNextPrayer() async {
    final nextPrayerTime = await getNextPrayerTime();
    if (nextPrayerTime == null) return 'Unknown';

    final now = DateTime.now();
    final difference = nextPrayerTime.difference(now);

    if (difference.inMinutes < 1) {
      return 'Now';
    } else if (difference.inHours < 1) {
      return '${difference.inMinutes}m';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ${difference.inMinutes.remainder(60)}m';
    } else {
      final days = difference.inDays;
      final hours = difference.inHours.remainder(24);
      return '${days}d ${hours}h';
    }
  }

  static Future<String> getPrayerTimesDebugInfo() async {
    final prayerTimes = await getPrayerTimes();
    if (prayerTimes == null) {
      return 'Unable to calculate prayer times - no location available';
    }

    final coords = await getStoredCoordinates();
    final methodIndex =
        (await SharedPreferences.getInstance()).getInt(_calculationMethodKey) ??
            6;
    final methodNames = getCalculationMethodNames();

    final StringBuffer debug = StringBuffer();
    debug.writeln('=== PRAYER TIMES DEBUG INFO ===');
    debug.writeln('Location: ${coords?.latitude}, ${coords?.longitude}');
    debug.writeln('Calculation Method: ${methodNames[methodIndex]}');
    debug.writeln('Date: ${DateTime.now().toLocal()}');
    debug.writeln('');

    debug.writeln('RAW UTC TIMES:');
    if (prayerTimes.fajr != null) {
      debug.writeln('Fajr: ${prayerTimes.fajr} UTC');
    }
    if (prayerTimes.dhuhr != null) {
      debug.writeln('Dhuhr: ${prayerTimes.dhuhr} UTC');
    }
    if (prayerTimes.asr != null) {
      debug.writeln('Asr: ${prayerTimes.asr} UTC');
    }
    if (prayerTimes.maghrib != null) {
      debug.writeln('Maghrib: ${prayerTimes.maghrib} UTC');
    }
    if (prayerTimes.isha != null) {
      debug.writeln('Isha: ${prayerTimes.isha} UTC');
    }
    debug.writeln('');

    debug.writeln('LOCAL TIMES:');
    if (prayerTimes.fajr != null) {
      debug.writeln('Fajr: ${_convertUtcToLocal(prayerTimes.fajr!)}');
    }
    if (prayerTimes.dhuhr != null) {
      debug.writeln('Dhuhr: ${_convertUtcToLocal(prayerTimes.dhuhr!)}');
    }
    if (prayerTimes.asr != null) {
      debug.writeln('Asr: ${_convertUtcToLocal(prayerTimes.asr!)}');
    }
    if (prayerTimes.maghrib != null) {
      debug.writeln('Maghrib: ${_convertUtcToLocal(prayerTimes.maghrib!)}');
    }
    if (prayerTimes.isha != null) {
      debug.writeln('Isha: ${_convertUtcToLocal(prayerTimes.isha!)}');
    }

    return debug.toString();
  }

  static Future<String> testIndonesianPrayerTimes() async {
    // Test with Jakarta coordinates: -6.2088, 106.8456
    final jakartaCoords = Coordinates(-6.2088, 106.8456);

    final prayerTimes = await getPrayerTimes(
      coordinates: jakartaCoords,
    );

    if (prayerTimes == null) {
      return 'Unable to calculate prayer times';
    }

    final StringBuffer result = StringBuffer();
    result.writeln('=== JAKARTA PRAYER TIMES TEST ===');
    result.writeln('Coordinates: -6.2088, 106.8456');
    result.writeln('Calculation Method: Indonesian (KEMENAG)');
    result.writeln('Date: ${DateTime.now().toLocal()}');
    result.writeln('');

    result.writeln('RAW UTC TIMES:');
    if (prayerTimes.fajr != null) {
      result.writeln('Fajr: ${prayerTimes.fajr} UTC');
    }
    if (prayerTimes.dhuhr != null) {
      result.writeln('Dhuhr: ${prayerTimes.dhuhr} UTC');
    }
    if (prayerTimes.asr != null) {
      result.writeln('Asr: ${prayerTimes.asr} UTC');
    }
    if (prayerTimes.maghrib != null) {
      result.writeln('Maghrib: ${prayerTimes.maghrib} UTC');
    }
    if (prayerTimes.isha != null) {
      result.writeln('Isha: ${prayerTimes.isha} UTC');
    }
    result.writeln('');

    result.writeln('LOCAL TIMES:');
    if (prayerTimes.fajr != null) {
      result.writeln('Subuh: ${_convertUtcToLocal(prayerTimes.fajr!)}');
    }
    if (prayerTimes.dhuhr != null) {
      result.writeln('Dzuhur: ${_convertUtcToLocal(prayerTimes.dhuhr!)}');
    }
    if (prayerTimes.asr != null) {
      result.writeln('Asr: ${_convertUtcToLocal(prayerTimes.asr!)}');
    }
    if (prayerTimes.maghrib != null) {
      result.writeln('Maghrib: ${_convertUtcToLocal(prayerTimes.maghrib!)}');
    }
    if (prayerTimes.isha != null) {
      result.writeln('Isha: ${_convertUtcToLocal(prayerTimes.isha!)}');
    }

    return result.toString();
  }

  static Future<String> getLocationDebugInfo() async {
    final coords = await getStoredCoordinates();
    final StringBuffer debug = StringBuffer();

    debug.writeln('=== LOCATION DEBUG INFO ===');
    if (coords != null) {
      debug.writeln(
          'Current coordinates: ${coords.latitude}, ${coords.longitude}');
    } else {
      debug.writeln('No coordinates available');
    }

    try {
      LocationPermission permission = await Geolocator.checkPermission();
      debug.writeln('Location permission: $permission');

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      debug.writeln('Location service enabled: $serviceEnabled');
    } catch (e) {
      debug.writeln('Error checking location status: $e');
    }

    return debug.toString();
  }
}
