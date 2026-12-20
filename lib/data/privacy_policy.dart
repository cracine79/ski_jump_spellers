// The privacy policy, shown in the app (Settings, behind the grown-up lock).
// The same words are in docs/privacy-policy.html, the web page the App Store
// listing links to: change both together, and the date.
//
// Before release, fill in the developer name and contact email below and in
// the web page.

/// When this policy last changed.
const privacyPolicyDate = 'December 20, 2026';

/// Who makes the app, and how parents reach them.
const privacyDeveloper = '[Developer name]';
const privacyContact = '[contact email]';

/// The policy, one heading and its paragraphs at a time.
const privacyPolicy = <(String, List<String>)>[
  (
    'The short version',
    [
      'Ski Jump Spellers does not collect, store or share any personal '
          'information about your child or you. Everything the app saves '
          'stays on your device.',
    ],
  ),
  (
    'What we collect',
    [
      'Nothing. The app has no accounts, no sign-up, no ads, no analytics '
          'and no tracking. It does not connect to the internet.',
    ],
  ),
  (
    'What stays on your device',
    [
      'To keep your child\'s place in the game, the app saves these on the '
          'device only: game progress, badges, snowflakes, worlds and '
          'characters, settings, and any spelling lists a grown-up types in.',
      'We never see this information. Deleting the app deletes it.',
    ],
  ),
  (
    'Voices',
    [
      'The voices that read the built-in words are recordings that come '
          'with the app. Words a grown-up types in are read by the device\'s '
          'own built-in voice. The app does not send them anywhere.',
      'The app never uses the microphone or camera.',
    ],
  ),
  (
    'Purchases',
    [
      'Worlds in the shop are bought with snowflakes earned in the game, '
          'not real money.',
    ],
  ),
  (
    'Children',
    [
      'Ski Jump Spellers is made for children. Because we collect no '
          'personal information, there is nothing for us to share, sell or '
          'delete. The grown-ups\' screens are behind a question only a '
          'grown-up can answer.',
    ],
  ),
  (
    'Changes',
    [
      'If the app ever changes what it collects, we will update this policy '
          'and its date before that version comes out.',
    ],
  ),
  ('Questions', ['Contact $privacyDeveloper at $privacyContact.']),
];
