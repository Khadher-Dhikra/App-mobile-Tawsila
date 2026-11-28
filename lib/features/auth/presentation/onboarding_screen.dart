import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/router/onboarding_flag.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/governorate_image.dart';

class _Slide {
  const _Slide(this.gov, this.title, this.text, this.icon);

  final String gov;
  final String title;
  final String text;
  final IconData icon;
}

const _slides = [
  _Slide(
    'sousse',
    'Voyagez entre les 24 gouvernorats',
    'De Bizerte à Tataouine, trouvez un trajet ou proposez vos places libres '
        'et partagez les frais en dinars.',
    Icons.route_rounded,
  ),
  _Slide(
    'kairouan',
    'Des réservations fiables',
    'Le conducteur accepte ou refuse chaque demande. Les places restantes '
        'sont mises à jour sans double réservation.',
    Icons.verified_rounded,
  ),
  _Slide(
    'tozeur',
    'Vos coordonnées protégées',
    'Votre numéro n’apparaît qu’après acceptation, et un code à usage unique '
        'confirme le départ au point de rencontre.',
    Icons.lock_rounded,
  ),
];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _finish(String route) async {
    await ref.read(onboardingSeenProvider.notifier).markSeen();
    if (mounted) context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _slides.length - 1;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _finish(Routes.login),
                child: const Text('Passer'),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _page,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) {
                  final s = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      children: [
                        Expanded(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: GovernorateImage(
                                  governorateId: s.gov,
                                  radius: 28,
                                  showLabel: true,
                                ),
                              ),
                              Positioned(
                                bottom: -24,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    width: 60,
                                    height: 60,
                                    decoration: BoxDecoration(
                                      color: AppColors.accent,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 4,
                                      ),
                                    ),
                                    child: Icon(s.icon, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 44),
                        Text(
                          s.title,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          s.text,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _index ? 26 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? AppColors.primary
                          : AppColors.border,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: last
                          ? () => _finish(Routes.register)
                          : () => _page.nextPage(
                              duration: const Duration(milliseconds: 350),
                              curve: Curves.easeOutCubic,
                            ),
                      child: Text(last ? 'Créer un compte' : 'Suivant'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => _finish(Routes.login),
                    child: const Text('J’ai déjà un compte'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
