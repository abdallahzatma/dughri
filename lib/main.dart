import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brand.dart';
import 'core.dart';
import 'phone.dart';
import 'screens/log.dart';
import 'screens/people.dart';
import 'screens/qr.dart';
import 'screens/send.dart';
import 'screens/settings.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(DughriApp(store: Store(await SharedPreferences.getInstance())));
}

class DughriApp extends StatelessWidget {
  const DughriApp({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => MaterialApp(
      title: 'دُغري',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: themeFor(Tones.light, Brightness.light),
      darkTheme: themeFor(Tones.dark, Brightness.dark),
      themeMode: switch (store.theme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      builder: (context, child) => LockGate(store: store, child: child!),
      home: Shell(store: store),
    ),
  );
}

/// Sits above every screen and sheet, so nothing shows while locked.
/// The app unlocks with the phone's own fingerprint or screen lock.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.store, required this.child});
  final Store store;
  final Widget child;
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  // A short trip to the phone's USSD screen should not lock the app.
  static const _grace = Duration(seconds: 90);
  late bool _locked = widget.store.lock;
  DateTime? _leftAt;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.store.lock) {
      Phone.secure(true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _leftAt = DateTime.now();
    if (state == AppLifecycleState.resumed) {
      final left = _leftAt;
      _leftAt = null;
      if (widget.store.lock && left != null && DateTime.now().difference(left) > _grace) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    try {
      final ok = await LocalAuthentication().authenticate(
        localizedReason: 'افتح دُغري',
        persistAcrossBackgrounding: true,
      );
      if (ok && mounted) setState(() => _locked = false);
    } on LocalAuthException {
      // Cancelled or unavailable: stay locked, the button tries again.
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ExcludeSemantics(excluding: _locked, child: widget.child),
      if (_locked)
        Positioned.fill(
          child: Material(
            color: Brand.cobalt,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 120, height: 120, child: CustomPaint(painter: DalMark())),
                const SizedBox(height: 12),
                const Text(
                  'دُغري مقفل',
                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Brand.saffron, foregroundColor: Brand.ink),
                  onPressed: _unlock,
                  child: const Text('افتح'),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.store});
  final Store store;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  final _number = TextEditingController();
  final _amount = TextEditingController();
  final _merchant = ValueNotifier(false);
  ({String number, String wallet})? _scanned;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshContacts();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may have added a name, or changed the permission, while away.
    if (state == AppLifecycleState.resumed) _refreshContacts();
  }

  /// Silent: does nothing visible unless names were already allowed.
  Future<void> _refreshContacts() async {
    try {
      await store.loadContacts();
    } on PlatformException catch (e) {
      debugPrint('Could not read contacts: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _number.dispose();
    _amount.dispose();
    _merchant.dispose();
    super.dispose();
  }

  /// Puts a recipient into the send screen. Nothing is dialed from here.
  /// [wallet] is the recipient's; the user's own wallet stays as they chose it.
  void _fill(String number, {String? wallet, double? amount}) {
    _merchant.value = false;
    _number.text = spacedNumber(number);
    if (amount != null) _amount.text = plainAmount(amount);
    setState(() {
      _scanned = wallet == null ? null : (number: number, wallet: wallet);
      _tab = 0;
    });
  }

  /// Fills in an earlier transfer again, from the same wallet.
  void _repeat(Tx tx) {
    store.wallet = tx.wallet;
    store.commit();
    _fill(tx.number, amount: tx.amount);
    _merchant.value = tx.merchant;
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['دُغري', 'الكود المربّع', 'المستفيدين', 'السجل', 'الإعدادات'];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 18,
        title: Row(
          children: [
            const Logo(),
            const SizedBox(width: 10),
            Text(titles[_tab], style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
      body: SafeArea(
        child: switch (_tab) {
          0 => SendScreen(
            store: store,
            number: _number,
            amount: _amount,
            merchant: _merchant,
            scanned: _scanned,
            onPeople: () => setState(() => _tab = 2),
          ),
          1 => QrScreen(store: store, onRead: _fill),
          2 => PeopleScreen(
            store: store,
            onPick: (p) => _fill(p.number, wallet: p.wallet),
            onPickContact: (c) => _fill(c.number),
          ),
          3 => LogScreen(store: store, onRepeat: _repeat),
          _ => SettingsScreen(store: store),
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.send_rounded), label: 'تحويل'),
          NavigationDestination(icon: Icon(Icons.qr_code_rounded), label: 'QR'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), label: 'المستفيدين'),
          NavigationDestination(icon: Icon(Icons.bar_chart_rounded), label: 'السجل'),
          NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'الإعدادات'),
        ],
      ),
    );
  }
}
