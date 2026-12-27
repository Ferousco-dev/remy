/// What the picker offers, and the rule for closing the sheet by dragging.
/// No Flutter imports, so it tests fast.
library;

class ModelChoice {
  const ModelChoice({
    required this.id,
    required this.name,
    required this.blurb,
    this.needsKey = false,
  });

  final String id;
  final String name;
  final String blurb;

  /// A cloud model. It cannot be picked until its key is added, and it is
  /// what makes pictures and voice notes work.
  final bool needsKey;
}

// Stand-in list until the core reports which models are really connected.
const modelChoices = <ModelChoice>[
  ModelChoice(
    id: 'local',
    name: 'On this phone',
    blurb: 'Private, works offline',
  ),
  ModelChoice(
    id: 'claude',
    name: 'Claude',
    blurb: 'Not connected',
    needsKey: true,
  ),
  ModelChoice(
    id: 'gemini',
    name: 'Gemini',
    blurb: 'Not connected',
    needsKey: true,
  ),
  ModelChoice(
    id: 'openai',
    name: 'OpenAI',
    blurb: 'Not connected',
    needsKey: true,
  ),
];

class ConnectorChoice {
  const ConnectorChoice({required this.id, required this.name});

  final String id;
  final String name;
}

// Stand-in list until the core can talk to real connectors.
const connectorChoices = <ConnectorChoice>[
  ConnectorChoice(id: 'calendar', name: 'Calendar'),
  ConnectorChoice(id: 'gmail', name: 'Gmail'),
  ConnectorChoice(id: 'drive', name: 'Drive'),
  ConnectorChoice(id: 'notion', name: 'Notion'),
  ConnectorChoice(id: 'github', name: 'GitHub'),
];

/// The connectors that start switched on.
const connectorsOnAtStart = <String>{'calendar', 'gmail', 'github'};

enum Effort {
  low('Low'),
  medium('Medium'),
  high('High'),
  extra('Extra'),
  max('Max'),
  overdrive('Overdrive');

  const Effort(this.label);

  final String label;

  static const standard = Effort.high;
}

enum SheetRelease { dismiss, restore }

/// [dragged] is how far down the sheet sits in px, [velocity] is px per second
/// (down is positive) and [height] is the sheet's height.
SheetRelease decideSheetRelease({
  required double dragged,
  required double velocity,
  required double height,
}) {
  if (dragged > 0.3 * height) return SheetRelease.dismiss;
  if (velocity > 800 && dragged > 24) return SheetRelease.dismiss;
  return SheetRelease.restore;
}
