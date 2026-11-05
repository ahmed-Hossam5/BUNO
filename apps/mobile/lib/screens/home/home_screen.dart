import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app_routes.dart';
import '../../data/mock_exam.dart';
import '../../data/repositories.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_settings.dart';
import '../../data/mock_sos.dart';
import '../../data/mock_wrapped.dart';
import '../../data/phone_battery.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_bay_tile.dart' show chargeColor;
import '../../widgets/buno_bottom_nav.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_charge_ring.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';
import '../exam/exam_cards.dart';
import '../sos/sos_screen.dart' show openSos;
import '../wrapped/wrapped_banner.dart';
import 'home_top_bar.dart';
import '../../l10n/buno_locale.dart';

/// What home leads with, from the phone battery and the rental.
enum HomeMode {
  /// 20% or more (or unreadable): calm, nearest station.
  calm,

  /// Below [HomeScreen.reserveBelow] and not charging: red ring, reserve.
  low,

  /// Charging while a Buno unit is rented (reference 58).
  buno,
}

/// Home (references 57, 58): the phone's charge in a big ring, then the
/// nearest station (or the running rental) and the main button. Mock data.
/// In exam week ([MockSettings.examMode], or [exam] on /exam) the next
/// exam and the study-night pack lead (reference 55).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.exam = false});

  /// Shows the exam-week cards whatever [MockSettings.examMode] says.
  final bool exam;

  /// Below this charge (and not charging) home turns red and the main
  /// button reserves a unit instead of scanning.
  static const reserveBelow = 20;

  static HomeMode modeFor(BatteryReading r, {required bool renting}) {
    if (r.charging && renting) return HomeMode.buno;
    final p = r.percent;
    if (p != null && p < reserveBelow && !r.charging) return HomeMode.low;
    return HomeMode.calm;
  }

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _tab = 0;

  /// Horizontal screen margin measured on the reference (22pt).
  static const _gutter = 22.0;

  static List<BunoNavItem> get _navItems => [
    BunoNavItem(icon: BunoIcons.home, label: tr('الرئيسية', 'Home')),
    BunoNavItem(icon: BunoIcons.history, label: tr('رحلاتي', 'Trips')),
    BunoNavItem(icon: BunoIcons.wallet, label: tr('المحفظة', 'Wallet')),
    BunoNavItem(icon: BunoIcons.profile, label: tr('حسابي', 'Profile')),
  ];

  /// Keeps the rental's elapsed time fresh; runs only while renting.
  Timer? _ticker;

  static bool get _renting => rentalSession.state == RentalState.active;

  @override
  void initState() {
    super.initState();
    rentalSession.addListener(_onRental);
    _syncTicker();
  }

  @override
  void dispose() {
    rentalSession.removeListener(_onRental);
    _ticker?.cancel();
    super.dispose();
  }

  void _onRental() {
    if (!mounted) return;
    // Other screens change the rental while building (e.g. /release starts
    // the unlock); rebuild after that frame.
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) => _onRental());
      return;
    }
    _syncTicker();
    setState(() {});
  }

  void _syncTicker() {
    if (_renting) {
      _ticker ??= Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _onScan() => Navigator.of(context)
      .pushNamed(MockSettings.simulateOffline.value ? AppRoutes.offline : AppRoutes.scan);

  void _onStudyNight() {
    studyNight.start();
    Navigator.of(context).pushNamed(AppRoutes.examNight);
  }

  void _onReserve() => Navigator.of(context)
      .pushNamed(reservationSession.current == null ? AppRoutes.reserve : AppRoutes.reserved);

  /// "+N%" gained since pickup; null when either reading is unknown.
  static int? get _gain {
    final now = PhoneBattery.shared.reading.percent, then = rentalSession.phoneChargeAtPickup;
    return now == null || then == null ? null : now - then;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              // The profile button's 44pt touch target overhangs its 40pt
              // circle by 2pt; the reference aligns the circle to the gutter.
              padding: const EdgeInsetsDirectional.fromSTEB(_gutter, 18, _gutter - 2, 0),
              child: ListenableBuilder(
                listenable: PhoneBattery.shared,
                builder: (context, _) => HomeTopBar(battery: PhoneBattery.shared.reading),
              ),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge(
                [
                  PhoneBattery.shared, reservationSession, sosSession, MockSettings.examMode, studyNight,
                  MockSettings.wrappedNow, MockWrapped.dismissed,
                ],
              ),
              builder: (context, _) {
                final reading = PhoneBattery.shared.reading;
                final mode = HomeScreen.modeFor(reading, renting: _renting);
                final exam = widget.exam || MockSettings.examMode.value;
                final wrapped = MockWrapped.bannerVisible;
                return Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, c) => SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: c.maxHeight),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: _gutter, vertical: BunoSpace.s4),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (wrapped) ...[
                                      WrappedBanner(onOpen: () => Navigator.of(context).pushNamed(AppRoutes.wrapped)),
                                      const SizedBox(height: BunoSpace.s5),
                                    ],
                                    if (exam) ...[
                                      ExamHomeCards(onNight: _onStudyNight),
                                      const SizedBox(height: BunoSpace.s6),
                                    ],
                                    _BatteryHero(
                                      reading: reading,
                                      mode: mode,
                                      gain: _gain,
                                      // The exam cards take the room; the ring shrinks.
                                      ringSize: exam
                                          ? (c.maxHeight * 0.3).clamp(120.0, 160.0)
                                          : wrapped
                                          ? (c.maxHeight * 0.42).clamp(120.0, 200.0)
                                          : (c.maxHeight * 0.58).clamp(140.0, 220.0),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(BunoSpace.s4, 0, BunoSpace.s4, BunoSpace.s4),
                      child: _renting
                          ? _RentalCard(
                              elapsed: rentalSession.duration ?? Duration.zero,
                              onReturn: () => Navigator.of(context).pushNamed(AppRoutes.returnUnit),
                            )
                          : _StationCard(
                              station: Repos.stations.nearestReady() ?? Repos.stations.all.first,
                              reserve: mode == HomeMode.low || reservationSession.current != null,
                              // «إلحقني» under the low-battery button; hidden
                              // once today's is used and answered.
                              askFriend: mode == HomeMode.low &&
                                  (sosSession.canSendToday || sosSession.state != SosState.idle),
                              onScan: _onScan,
                              onReserve: _onReserve,
                              onAskFriend: () => openSos(context),
                              onShowAll: () => Navigator.of(context).pushNamed(AppRoutes.stations),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      // In the Scaffold slot so toasts float above it (components.md Toast).
      bottomNavigationBar: BunoBottomNav(
        items: _navItems,
        currentIndex: _tab,
        onSelected: (i) => AppRoutes.goToTab(context, i, _tab),
      ),
    );
  }
}

/// The phone's charge in the ring, then a headline and one line (or, when
/// charging from Buno, what it gained since pickup).
class _BatteryHero extends StatelessWidget {
  const _BatteryHero({required this.reading, required this.mode, required this.gain, required this.ringSize});

  final BatteryReading reading;
  final HomeMode mode;
  final int? gain;
  final double ringSize;

  @override
  Widget build(BuildContext context) {
    final percent = reading.percent;
    final color = switch (mode) {
      HomeMode.low => BunoColors.error,
      HomeMode.buno => BunoColors.primary,
      HomeMode.calm when reading.charging => BunoColors.primary,
      HomeMode.calm => percent == null ? BunoDark.text_secondary : chargeColor(percent),
    };
    final label = switch (mode) {
      HomeMode.buno => tr('بيشحن من بونو', 'Charging from Buno'),
      HomeMode.calm when reading.charging => tr('بيشحن', 'charging'),
      _ => tr('موبايلك', 'Your phone'),
    };
    final (headline, line) = switch (mode) {
      HomeMode.low => (tr('موبايلك هيفصل قريب', 'Your phone will die soon'), tr('احجز وحدة دلوقتي وامشي ليها، محدش هياخدها قبلك.', "Reserve a unit now and walk to it. Nobody will take it before you.")),
      HomeMode.calm when reading.charging => (tr('موبايلك بيشحن', 'Your phone is charging'), tr('أقرب محطة على بعد [الوقت]', 'Nearest station is [time] away')),
      _ => (tr('بونو قريب منك لو احتجته', 'Buno is close if you need it'), tr('أقرب محطة على بعد [الوقت]', 'Nearest station is [time] away')),
    };
    final big = ringSize * 0.27;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: percent == null ? tr('بطارية موبايلك مش معروفة', "Your phone's battery is unknown") : tr('بطارية موبايلك $percent%، $label', "Your phone's battery is $percent%, $label"),
          excludeSemantics: true,
          child: BunoChargeRing(
            progress: (percent ?? 0) / 100,
            size: ringSize,
            strokeWidth: 16,
            color: color,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (reading.charging) BunoIcon(BunoIcons.charging, size: BunoSize.iconMd, color: color),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: percent == null ? '--' : '$percent'),
                    TextSpan(text: '%', style: TextStyle(fontSize: big / 2)),
                  ]),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontFamily: BunoFonts.sora,
                    fontWeight: FontWeight.w700,
                    fontSize: big,
                    height: 1.1,
                    letterSpacing: -0.03 * big,
                    color: BunoDark.text_primary,
                  ),
                ),
                BunoText(label, style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w600, color: color)),
              ],
            ),
          ),
        ),
        const SizedBox(height: BunoSpace.s6),
        if (mode == HomeMode.buno)
          _GainPill(gain: gain)
        else ...[
          BunoText(
            headline,
            textAlign: TextAlign.center,
            style: BunoType.h3.copyWith(
              fontWeight: FontWeight.w700,
              color: mode == HomeMode.low ? BunoColors.error : BunoDark.text_primary,
            ),
          ),
          const SizedBox(height: BunoSpace.s1),
          BunoText(
            line,
            textAlign: TextAlign.center,
            style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
          ),
        ],
      ],
    );
  }
}

/// "+16% من ساعة ما خدته"; the number is a placeholder when the charge at
/// pickup wasn't readable.
class _GainPill extends StatelessWidget {
  const _GainPill({required this.gain});

  final int? gain;

  @override
  Widget build(BuildContext context) {
    final style = BunoType.bodySm.copyWith(fontWeight: FontWeight.w600, color: BunoColors.primary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4, vertical: BunoSpace.s2),
      decoration: BoxDecoration(
        color: BunoColors.primary_soft,
        borderRadius: BorderRadius.circular(BunoRadius.pill),
      ),
      child: Text.rich(
        TextSpan(children: [
          // "+" inside the isolate so it stays before the number. The
          // placeholder is Arabic, so it keeps the Arabic font.
          if (gain == null)
            TextSpan(text: tr('+[النسبة]%', '+[percent]%'))
          else
            TextSpan(text: '\u2066+$gain%\u2069', style: BunoType.number(style)),
          TextSpan(text: tr(' من ساعة ما خدته', ' since you took it')),
        ]),
        style: style,
      ),
    );
  }
}

/// Rounded card at the bottom (references 57, 58).
class _BottomCard extends StatelessWidget {
  const _BottomCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(BunoSpace.s5),
      decoration: BoxDecoration(
        color: BunoDark.card,
        borderRadius: BorderRadius.circular(BunoRadius.xxl),
        border: Border.all(color: BunoDark.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// Nearest station (name, walk, best charge, its eight bays) with the main
/// button: reserve when the phone is low (or a bay is held), else scan.
/// With [askFriend], "اطلب من صاحبك" sits under the button.
class _StationCard extends StatelessWidget {
  const _StationCard({
    required this.station,
    required this.reserve,
    required this.askFriend,
    required this.onScan,
    required this.onReserve,
    required this.onAskFriend,
    required this.onShowAll,
  });

  final Station station;
  final bool reserve;
  final bool askFriend;
  final VoidCallback onScan;
  final VoidCallback onReserve;
  final VoidCallback onAskFriend;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final best = station.bestCharge ?? station.topCharge;
    final secondary = BunoType.caption.copyWith(color: BunoDark.text_secondary);
    return _BottomCard(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BunoText(tr('أقرب محطة', 'Nearest station'), style: secondary),
                  BunoText(
                    station.name,
                    maxLines: 1,
                    style: BunoType.title.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Row(
                    children: [
                      const BunoIcon(BunoIcons.location, size: BunoSize.iconSm, color: BunoDark.text_secondary),
                      const SizedBox(width: BunoSpace.s1),
                      Flexible(child: BunoText(tr('[الوقت] مشي', '[time] walk'), style: secondary, maxLines: 1)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: BunoSpace.s3),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                BunoText(
                  best == null ? '--%' : '$best%',
                  style: BunoType.h2.copyWith(color: chargeColor(best)),
                ),
                BunoText(tr('أعلى شحن · ${station.readyCount} جاهزين', 'Top charge · ${station.readyCount} ready'), style: secondary),
                const SizedBox(height: BunoSpace.s2),
                _BayBars(bays: station.bays),
              ],
            ),
          ],
        ),
        const SizedBox(height: BunoSpace.s4),
        if (reserve)
          BunoPrimaryButton(label: tr('احجزلي وودّيني', 'Reserve and take me'), icon: BunoIcons.location, onPressed: onReserve)
        else
          BunoPrimaryButton(
            label: tr('امسح وخد بونو', 'Scan and take a Buno'),
            leading: const BunoLottieIcon(name: 'scan', loop: true, color: BunoDark.on_primary),
            onPressed: onScan,
          ),
        if (askFriend)
          BunoTextLink(tr('اطلب من صاحبك', 'Ask a friend'), onTap: onAskFriend, color: BunoColors.primary)
        else
          const SizedBox(height: BunoSpace.s2),
        // The reference draws this action 44pt high (the touch minimum),
        // not the 52pt default of the secondary-button spec.
        BunoSecondaryButton(label: tr('وريني كل المحطات القريبة', 'Show all nearby stations'), height: 44, onPressed: onShowAll),
      ],
    );
  }
}

/// One small bar per bay, bay 1 at the start, filled to its charge.
class _BayBars extends StatelessWidget {
  const _BayBars({required this.bays});

  final List<int?> bays;

  static const _width = 12.0;
  static const _height = 22.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('الخانات: ${bays.where((b) => b != null).length} فيها وحدات من ${bays.length}', 'Bays: ${bays.where((b) => b != null).length} of ${bays.length} have units'),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, charge) in bays.indexed) ...[
            if (i > 0) const SizedBox(width: BunoSpace.s1),
            Container(
              width: _width,
              height: _height,
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: BunoDark.border,
                borderRadius: BorderRadius.circular(BunoRadius.xs / 2),
              ),
              child: charge == null
                  ? null
                  : FractionallySizedBox(
                      widthFactor: 1,
                      heightFactor: (charge / 100).clamp(0.15, 1.0),
                      child: ColoredBox(color: chargeColor(charge)),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The running rental (reference 58): time, cost so far, nearest station,
/// and "رجّعه".
class _RentalCard extends StatelessWidget {
  const _RentalCard({required this.elapsed, required this.onReturn});

  final Duration elapsed;
  final VoidCallback onReturn;

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final time = '${_two(elapsed.inHours)}:${_two(elapsed.inMinutes % 60)}';
    return _BottomCard(
      children: [
        Row(
          children: [
            Expanded(child: _Stat(value: time, label: tr('من أول ساعة', 'of the first hour'))),
            Expanded(child: _Stat(value: tr('[السعر]', '[Price]'), label: tr('لحد دلوقتي', 'so far'))),
            Expanded(child: _Stat(value: tr('[الوقت]', '[Time]'), label: tr('لأقرب محطة', 'to the nearest station'))),
          ],
        ),
        const SizedBox(height: BunoSpace.s4),
        BunoPrimaryButton(label: tr('رجّعه', 'Return it'), onPressed: onReturn),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        BunoText(value, maxLines: 1, style: BunoType.title.copyWith(fontWeight: FontWeight.w700)),
        BunoText(label, maxLines: 1, style: BunoType.caption.copyWith(color: BunoDark.text_secondary)),
      ],
    );
  }
}
