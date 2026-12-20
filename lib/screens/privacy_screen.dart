import 'package:material_ui/material_ui.dart';

import '../data/privacy_policy.dart';
import '../game/theme.dart';
import 'widgets/storybook.dart';

/// The privacy policy, for grown-ups (opened from Settings after the
/// grown-up question).
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Palette.sky, Palette.skyLight, Palette.sunsetLilac],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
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
                ),
              ),
              const FittedBox(
                child: OutlinedTitle(
                  'PRIVACY',
                  fill: Palette.snowHighlight,
                  fontSize: 46,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Palette.snowHighlight,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Palette.ink, width: 3),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Privacy Policy',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: Palette.ink,
                          ),
                        ),
                        const Text(
                          'Last updated $privacyPolicyDate',
                          style: TextStyle(
                            fontSize: 14,
                            color: Palette.inkSoft,
                          ),
                        ),
                        for (final (heading, paragraphs) in privacyPolicy) ...[
                          const SizedBox(height: 18),
                          Text(
                            heading,
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: Palette.skyDeep,
                            ),
                          ),
                          for (final p in paragraphs)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                p,
                                style: const TextStyle(
                                  fontSize: 16,
                                  height: 1.35,
                                  color: Palette.ink,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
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
