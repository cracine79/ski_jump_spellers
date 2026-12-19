import 'package:material_ui/material_ui.dart';

import '../game/theme.dart';
import '../logic/snowflake_bank.dart';
import '../logic/themes.dart';
import '../services/sound_effects.dart';
import 'widgets/storybook.dart';

/// The Shop: themes to buy with snowflakes.
///
/// Snowflakes to spend are shown at the top. Each theme is a card with a
/// picture, its name and a button: its price (to buy), Use, or In Use.
/// Buying asks first, so a tap by mistake doesn't spend anything.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, this.snowflakeBank, this.themeStore});

  /// Where the snowflakes and themes are kept. Left out, the device.
  final SnowflakeBank? snowflakeBank;
  final ThemeStore? themeStore;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  late final SnowflakeBank _bank =
      widget.snowflakeBank ?? DeviceSnowflakeBank();
  late final ThemeStore _store = widget.themeStore ?? DeviceThemeStore();

  int? _lifetime;
  int _spent = 0;
  Set<String> _owned = {};
  bool _busy = false;

  int get _balance =>
      ThemeShop.balance(lifetime: _lifetime ?? 0, spent: _spent);

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final lifetime = await _bank.total();
    final spent = await _store.spent();
    final owned = await _store.owned();
    if (!mounted) return;
    setState(() {
      _lifetime = lifetime;
      _spent = spent;
      _owned = owned;
    });
  }

  Future<void> _buy(GameTheme theme) async {
    if (_busy) return;
    MenuSounds.tap();
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => _ConfirmBuy(theme: theme, balance: _balance),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    final result = await ThemeShop.buy(_store, theme, lifetime: _lifetime ?? 0);
    await _refresh();
    if (!mounted) return;
    setState(() => _busy = false);
    if (result == BuyResult.bought) MenuSounds.fanfare();
  }

  Future<void> _use(GameTheme theme) async {
    if (_busy) return;
    MenuSounds.tap();
    await ThemeShop.use(_store, theme);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1B2466), Color(0xFF3A3C98), Color(0xFF8E7CE6)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    IconButton(
                      iconSize: 28,
                      style: IconButton.styleFrom(
                        backgroundColor: Palette.snowHighlight,
                        foregroundColor: Palette.ink,
                        side: const BorderSide(color: Palette.ink, width: 3),
                      ),
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Spacer(),
                    if (_lifetime != null) SnowflakeCount(count: _balance),
                  ],
                ),
              ),
              const FittedBox(
                child: OutlinedTitle(
                  'SHOP',
                  fill: Palette.snowHighlight,
                  fontSize: 44,
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 2, 16, 10),
                child: Text(
                  'Spend your snowflakes on new places to ski!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Expanded(
                child: ValueListenableBuilder<GameTheme>(
                  valueListenable: ActiveTheme.current,
                  builder: (context, current, _) => ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      for (final theme in allThemes)
                        _ThemeCard(
                          theme: theme,
                          owned: ThemeShop.owns(_owned, theme),
                          inUse: theme.id == current.id,
                          canAfford: _balance >= theme.price,
                          loading: _lifetime == null,
                          onBuy: () => _buy(theme),
                          onUse: () => _use(theme),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A navy pill with a snowflake and a number: the snowflakes there are
/// to spend.
class SnowflakeCount extends StatelessWidget {
  const SnowflakeCount({super.key, required this.count, this.size = 40});

  final int count;

  /// The pill's height.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$count snowflakes',
      excludeSemantics: true,
      child: Container(
        height: size,
        padding: EdgeInsets.symmetric(horizontal: size * 0.3),
        decoration: BoxDecoration(
          color: const Color(0xFF0B1A45),
          borderRadius: BorderRadius.circular(size / 2),
          border: Border.all(color: Colors.white, width: 2.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.ac_unit_rounded,
              color: const Color(0xFF7FD6FF),
              size: size * 0.6,
            ),
            SizedBox(width: size * 0.12),
            Text(
              '$count',
              style: TextStyle(
                fontSize: size * 0.5,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One theme: its picture (the top of its start screen), name, a line
/// about it, and its button.
class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.owned,
    required this.inUse,
    required this.canAfford,
    required this.loading,
    required this.onBuy,
    required this.onUse,
  });

  final GameTheme theme;
  final bool owned, inUse, canAfford, loading;
  final VoidCallback onBuy, onUse;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Palette.snowHighlight,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: inUse ? const Color(0xFFFFC928) : Palette.ink,
          width: inUse ? 5 : 3,
        ),
        boxShadow: const [BoxShadow(color: Palette.ink, offset: Offset(0, 5))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Image.asset(
              theme.background,
              fit: BoxFit.cover,
              // The sky and mountains, above the hill.
              alignment: const Alignment(0, -0.42),
              excludeFromSemantics: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        theme.name,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Palette.ink,
                        ),
                      ),
                      Text(
                        theme.blurb,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Palette.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (!loading) _button(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _button() {
    if (inUse) {
      return const _Pill(
        label: 'In Use',
        icon: Icons.check_rounded,
        color: Color(0xFFFFC928),
      );
    }
    if (owned) {
      return _Pill(label: 'Use', color: Palette.sky, onTap: onUse);
    }
    return _Pill(
      label: '${theme.price}',
      icon: Icons.ac_unit_rounded,
      color: canAfford ? const Color(0xFF5FD394) : const Color(0xFFD3D7E4),
      onTap: canAfford ? onBuy : null,
      semantics: canAfford
          ? 'Buy ${theme.name} for ${theme.price} snowflakes'
          : '${theme.name} costs ${theme.price} snowflakes. '
                'Keep collecting!',
    );
  }
}

/// A chunky rounded button for the cards. Faded, and does nothing, when
/// [onTap] is null.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.color,
    this.icon,
    this.onTap,
    this.semantics,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback? onTap;
  final String? semantics;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      label: semantics ?? label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 52,
          constraints: const BoxConstraints(minWidth: 96),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Palette.ink, width: 3),
            boxShadow: onTap == null
                ? null
                : const [BoxShadow(color: Palette.ink, offset: Offset(0, 4))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, color: Palette.ink, size: 24),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Palette.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Buy Northern Lights for 500 snowflakes?" with Yes and Not Yet.
class _ConfirmBuy extends StatelessWidget {
  const _ConfirmBuy({required this.theme, required this.balance});

  final GameTheme theme;
  final int balance;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Palette.snowHighlight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Palette.ink, width: 3),
      ),
      title: Text(
        'Buy ${theme.name}?',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w900,
          color: Palette.ink,
        ),
      ),
      content: Text(
        'It costs ${theme.price} snowflakes. '
        'You\'ll have ${balance - theme.price} left.',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: Palette.ink,
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceEvenly,
      actions: [
        _Pill(
          label: 'Not yet',
          color: const Color(0xFFD3D7E4),
          onTap: () => Navigator.of(context).pop(false),
        ),
        _Pill(
          label: 'Yes!',
          color: const Color(0xFF5FD394),
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}
