import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ============================================
// 1. SUPABASE CONFIGURATION
// ============================================

const String supabaseUrl =
    'https://xrbfyvywodqpzefoztnh.supabase.co';

const String supabasePublishableKey =
    'sb_publishable_3eOe9HVIPYlmxMW9zmCAIg_hc9RSG5n';

const String deviceId = 'home_01';

// ✅ গুরুত্বপূর্ণ: আপনার Supabase Edge Function-এর Device Secret
// Supabase Dashboard → Edge Functions → device-relays → Secrets থেকে কপি করুন
const String deviceSecret = '69C8C61D8C1051A56D325B42E4DB14A3F25AC99BD598A22A15EACADA1807E9C8';

// ✅ গুরুত্বপূর্ণ: Fixed User Credentials
// Supabase Dashboard → Authentication → Users থেকে ইমেইল/পাসওয়ার্ড
const String userEmail = 'test@test.com';
const String userPassword = '123456';

// ============================================
// 2. MAIN
// ============================================

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  runApp(const SmartHomeApp());
}

// ============================================
// 3. APP
// ============================================

class SmartHomeApp extends StatelessWidget {
  const SmartHomeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Home',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF10111A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B7CFF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SmartHomeScreen(),
    );
  }
}

// ============================================
// 4. RELAY MODEL
// ============================================

class RelayDevice {
  final int relayNumber;
  final String name;
  final String room;
  final IconData icon;

  bool isOn;

  RelayDevice({
    required this.relayNumber,
    required this.name,
    required this.room,
    required this.icon,
    this.isOn = false,
  });
}

// ============================================
// 5. SMART HOME SCREEN
// ============================================

class SmartHomeScreen extends StatefulWidget {
  const SmartHomeScreen({super.key});

  @override
  State<SmartHomeScreen> createState() => _SmartHomeScreenState();
}

class _SmartHomeScreenState extends State<SmartHomeScreen> {
  final SupabaseClient supabase = Supabase.instance.client;

  String? userId;
  bool isConnected = false;
  bool isLoading = true;
  bool isUpdating = false;
  String? errorMessage;

  StreamSubscription<List<Map<String, dynamic>>>? relaySubscription;

  final List<RelayDevice> devices = [
    RelayDevice(
      relayNumber: 1,
      name: 'Light 01',
      room: 'Living Room',
      icon: Icons.lightbulb_outline,
    ),
    RelayDevice(
      relayNumber: 2,
      name: 'Light 02',
      room: 'Bedroom',
      icon: Icons.lightbulb_outline,
    ),
    RelayDevice(
      relayNumber: 3,
      name: 'Fan',
      room: 'Living Room',
      icon: Icons.air,
    ),
    RelayDevice(
      relayNumber: 4,
      name: 'Socket',
      room: 'Kitchen',
      icon: Icons.power_outlined,
    ),
  ];

  int get activeCount => devices.where((d) => d.isOn).length;

  @override
  void initState() {
    super.initState();
    connectSupabase();
  }

  // ============================================
  // 6. AUTHENTICATION (FIXED USER)
  // ============================================

  Future<void> initializeAuthentication() async {
    // ✅ Fixed User Login - আর Anonymous User তৈরি হবে না
    debugPrint('LOGGING IN WITH FIXED USER...');
    
    final response = await supabase.auth.signInWithPassword(
      email: userEmail,
      password: userPassword,
    );

    final currentUser = response.user;

    if (currentUser == null) {
      throw Exception('Authentication failed. Check email/password.');
    }

    userId = currentUser.id;

    debugPrint('==============================');
    debugPrint('AUTH SUCCESS');
    debugPrint('USER ID: ${currentUser.id}');
    debugPrint('EMAIL: ${currentUser.email}');
    debugPrint('DEVICE ID: $deviceId');
    debugPrint('==============================');
  }

  // ============================================
  // 7. CONNECT SUPABASE
  // ============================================

  Future<void> connectSupabase() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      isConnected = false;
      errorMessage = null;
    });

    await relaySubscription?.cancel();
    relaySubscription = null;

    try {
      // STEP 1: AUTHENTICATION
      await initializeAuthentication();
      final currentUserId = userId!;

      // STEP 2: CHECK EXISTING RECORDS
      final existing = await supabase
          .from('relay_states')
          .select('relay_number')
          .eq('user_id', currentUserId)
          .eq('device_id', deviceId);

      final existingNumbers = existing
          .map((row) => row['relay_number'] as int)
          .toSet();

      debugPrint('DATABASE SUCCESS');
      debugPrint('EXISTING RECORDS: $existing');

      // STEP 3: CREATE MISSING RECORDS
      const relayNames = ['Light 01', 'Light 02', 'Fan', 'Socket'];
      final List<Map<String, dynamic>> missing = [];

      for (int i = 0; i < 4; i++) {
        if (!existingNumbers.contains(i + 1)) {
          missing.add({
            'user_id': currentUserId,
            'device_id': deviceId,
            'relay_number': i + 1,
            'relay_name': relayNames[i],
            'is_on': false,
          });
        }
      }

      if (missing.isNotEmpty) {
        await supabase.from('relay_states').insert(missing);
        debugPrint('MISSING RELAY RECORDS CREATED');
      }

      debugPrint('RELAY RECORDS READY');

      // STEP 4: REALTIME SUBSCRIPTION
      relaySubscription = supabase
          .from('relay_states')
          .stream(primaryKey: ['id'])
          .eq('user_id', currentUserId)
          .eq('device_id', deviceId)
          .order('relay_number')
          .listen(
        (data) {
          if (!mounted) return;

          debugPrint('REALTIME DATA: $data');

          for (final row in data) {
            final number = row['relay_number'] as int;
            final index = number - 1;

            if (index >= 0 && index < devices.length) {
              devices[index].isOn = row['is_on'] as bool;
            }
          }

          setState(() {
            isConnected = true;
            isLoading = false;
            errorMessage = null;
          });
        },
        onError: (error) {
          debugPrint('REALTIME ERROR: $error');
          if (!mounted) return;
          setState(() {
            isConnected = false;
            isLoading = false;
            errorMessage = error.toString();
          });
        },
      );
    } catch (e, stackTrace) {
      debugPrint('SUPABASE ERROR: $e');
      debugPrint('STACK TRACE: $stackTrace');
      if (!mounted) return;
      setState(() {
        isConnected = false;
        isLoading = false;
        errorMessage = e.toString();
      });
    }
  }

  // ============================================
  // 8. UPDATE INDIVIDUAL RELAY
  // ============================================

  Future<void> toggleRelay(int index, bool value) async {
    if (!isConnected || userId == null) return;

    final previousValue = devices[index].isOn;

    setState(() {
      devices[index].isOn = value;
    });

    try {
      final result = await supabase
          .from('relay_states')
          .update({
            'is_on': value,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', userId!)
          .eq('device_id', deviceId)
          .eq('relay_number', index + 1)
          .select('id, user_id, relay_number, is_on');

      if (result.isEmpty) {
        throw Exception('No relay record was updated.');
      }

      debugPrint('RELAY ${index + 1}: ${value ? "ON" : "OFF"}');
      debugPrint('DATABASE UPDATE RESULT: $result');

      // ✅ Edge Function কল করে ESP32-কে নোটিফাই করুন (ঐচ্ছিক)
      await notifyESP32();
    } catch (e) {
      debugPrint('RELAY UPDATE ERROR: $e');
      if (!mounted) return;
      setState(() {
        devices[index].isOn = previousValue;
      });
      showMessage('Relay update failed: $e');
    }
  }

  // ============================================
  // 9. NOTIFY ESP32 VIA EDGE FUNCTION
  // ============================================

  Future<void> notifyESP32() async {
    try {
      final response = await supabase.functions.invoke(
        'device-relays',
        body: {'device_id': deviceId},
        headers: {
          'x-device-secret': deviceSecret,
        },
      );

      debugPrint('EDGE FUNCTION RESPONSE: ${response.data}');
    } catch (e) {
      debugPrint('EDGE FUNCTION ERROR: $e');
      // এটি ঐচ্ছিক, তাই এরর দেখালেও অ্যাপ কাজ করবে
    }
  }

  // ============================================
  // 10. ALL ON / ALL OFF
  // ============================================

  Future<void> toggleAll(bool value) async {
    if (!isConnected || userId == null || isUpdating) return;

    final previousValues = devices.map((d) => d.isOn).toList();

    setState(() {
      isUpdating = true;
      for (final device in devices) {
        device.isOn = value;
      }
    });

    try {
      final result = await supabase
          .from('relay_states')
          .update({
            'is_on': value,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', userId!)
          .eq('device_id', deviceId)
          .select('id');

      if (result.length != devices.length) {
        throw Exception('Expected 4 records, updated ${result.length}.');
      }

      debugPrint('ALL RELAYS: ${value ? "ON" : "OFF"}');
      await notifyESP32();
    } catch (e) {
      debugPrint('MASTER CONTROL ERROR: $e');
      if (!mounted) return;
      setState(() {
        for (int i = 0; i < devices.length; i++) {
          devices[i].isOn = previousValues[i];
        }
      });
      showMessage('Update failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          isUpdating = false;
        });
      }
    }
  }

  // ============================================
  // 11. MESSAGE
  // ============================================

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  void dispose() {
    relaySubscription?.cancel();
    super.dispose();
  }

  // ============================================
  // 12. MAIN UI
  // ============================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF10111A),
        title: const Row(
          children: [
            Icon(Icons.home_rounded, color: Color(0xFF8B7CFF)),
            SizedBox(width: 10),
            Text('Smart Home', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: isLoading ? null : connectSupabase,
            icon: const Icon(Icons.refresh),
            tooltip: 'Reconnect',
          ),
        ],
      ),
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : errorMessage != null
                ? _buildErrorScreen()
                : _buildDashboard(),
      ),
    );
  }

  // ============================================
  // 13. ERROR SCREEN
  // ============================================

  Widget _buildErrorScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, color: Colors.redAccent, size: 55),
            const SizedBox(height: 16),
            const Text(
              'Supabase Connection Failed',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SelectableText(
              errorMessage ?? 'Unknown error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: connectSupabase,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================
  // 14. DASHBOARD
  // ============================================

  Widget _buildDashboard() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _welcomeCard(),
          const SizedBox(height: 20),
          _statusSection(),
          const SizedBox(height: 28),
          const Text(
            'My Devices',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: devices.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 190,
            ),
            itemBuilder: (context, index) => _relayCard(index),
          ),
          const SizedBox(height: 24),
          _masterControl(),
          const SizedBox(height: 24),
          _connectionCard(),
          const SizedBox(height: 25),
          Center(
            child: Text(
              'Smart Home Automation • v1.0.0',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================
  // 15. WELCOME CARD
  // ============================================

  Widget _welcomeCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF5545B9), Color(0xFF30265F)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Welcome Home 👋', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 10),
          const Text(
            'Control Your Home',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 8),
          const Text('Manage your devices from anywhere.', style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 18),
          Text(
            '$activeCount / 4 Devices Active',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // ============================================
  // 16. STATUS SECTION
  // ============================================

  Widget _statusSection() {
    return Row(
      children: [
        Expanded(
          child: _statusCard('Total Devices', '04', Icons.devices, const Color(0xFF8B7CFF)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _statusCard(
            'Active Devices',
            activeCount.toString().padLeft(2, '0'),
            Icons.power_settings_new,
            const Color(0xFF27D69A),
          ),
        ),
      ],
    );
  }

  Widget _statusCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1D2A),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          Text(title, style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
        ],
      ),
    );
  }

  // ============================================
  // 17. RELAY CARD
  // ============================================

  Widget _relayCard(int index) {
    final device = devices[index];
    final active = device.isOn;
    const activeColor = Color(0xFF8B7CFF);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF282342) : const Color(0xFF1B1D2A),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? activeColor.withOpacity(0.6) : Colors.white.withOpacity(0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(device.icon, color: active ? activeColor : Colors.grey, size: 28),
          const Spacer(),
          Text(device.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 3),
          Text(device.room, style: TextStyle(color: Colors.grey.shade500, fontSize: 10)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                active ? 'ON' : 'OFF',
                style: TextStyle(
                  color: active ? activeColor : Colors.grey,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              SizedBox(
                height: 28,
                child: Switch(
                  value: active,
                  activeTrackColor: activeColor,
                  onChanged: isUpdating ? null : (value) => toggleRelay(index, value),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================
  // 18. MASTER CONTROL
  // ============================================

  Widget _masterControl() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1D2A),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Master Control', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Control all relays at once.', style: TextStyle(color: Colors.grey, fontSize: 11)),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(child: _masterButton('ALL ON', const Color(0xFF27D69A), () => toggleAll(true))),
              const SizedBox(width: 12),
              Expanded(child: _masterButton('ALL OFF', const Color(0xFFFF647C), () => toggleAll(false))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _masterButton(String title, Color color, VoidCallback onTap) {
    return ElevatedButton(
      onPressed: isConnected && !isUpdating ? onTap : null,
      style: ElevatedButton.styleFrom(
        backgroundColor: color.withOpacity(0.13),
        foregroundColor: color,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
    );
  }

  // ============================================
  // 19. CONNECTION CARD
  // ============================================

  Widget _connectionCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1D2A),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(
            isConnected ? Icons.cloud_done : Icons.cloud_off,
            color: isConnected ? const Color(0xFF27D69A) : Colors.redAccent,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Supabase Cloud', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 4),
                Text(
                  isConnected ? 'Realtime Connected' : 'Disconnected',
                  style: const TextStyle(color: Colors.grey, fontSize: 10),
                ),
              ],
            ),
          ),
          Text(
            isConnected ? 'ONLINE' : 'OFFLINE',
            style: TextStyle(
              color: isConnected ? const Color(0xFF27D69A) : Colors.redAccent,
              fontWeight: FontWeight.bold,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}