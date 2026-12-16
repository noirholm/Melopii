class EqPreset {
  final String name;
  final List<double> gains;
  const EqPreset(this.name, this.gains);
}

const List<String> kEqBandLabels = [
  '31', '62', '125', '250', '500', '1K', '2K', '4K', '8K', '16K',
];

const List<EqPreset> kSoundWebsPresets = [
  EqPreset('Xpider Default', [3.0, 3.0, 1.5, 0.0, 0.0, 0.0, 0.8, 0.0, 1.8, 3.0]),
  EqPreset('Xpider Master', [5.5, 4.0, 2.5, 0.5, -0.5, 1.0, 2.5, 4.0, 5.0, 6.0]),
  EqPreset('Flat', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  EqPreset('Bass Extreme', [10.0, 8.5, 6.0, 3.0, 0.0, -1.0, 0.0, 1.0, 2.5, 3.0]),
  EqPreset('Sub-Bass Rumble', [9.0, 8.0, 5.0, 1.5, -0.5, -1.0, 0.0, 0.5, 1.5, 2.0]),
  EqPreset('Acoustic Warmth', [3.5, 3.0, 1.5, 1.0, 2.0, 2.5, 3.0, 3.5, 4.0, 3.0]),
  EqPreset('Club / Dance', [4.0, 4.0, 2.0, 0.0, 1.5, 2.5, 2.5, 2.0, 1.0, 0.0]),
  EqPreset('Electronic / EDM', [6.0, 5.0, 2.0, 0.0, -1.5, 2.0, 1.5, 3.5, 5.0, 5.5]),
  EqPreset('Hip-Hop & Rap', [6.5, 5.5, 3.0, 1.5, -1.0, -0.5, 1.5, 2.0, 3.0, 3.5]),
  EqPreset('Pop Vocal', [-1.0, 1.0, 2.5, 3.0, 3.5, 2.5, 1.0, 0.5, 1.5, 2.0]),
  EqPreset('Rock & Metal', [4.5, 3.0, 1.5, -1.5, -2.0, -0.5, 2.0, 3.5, 4.5, 5.0]),
  EqPreset('Classical Symphony', [4.0, 3.5, 2.5, 1.5, -1.0, -1.5, 0.5, 2.5, 3.5, 4.0]),
  EqPreset('Jazz & Blues', [3.0, 2.0, 1.0, 1.5, -1.5, -1.5, 0.0, 2.0, 3.0, 3.5]),
  EqPreset('Studio Monitor', [1.0, 0.5, 0.0, -0.5, 0.0, 0.5, 0.5, 0.0, -0.5, 0.0]),
  EqPreset('Vocal Clarity', [-2.0, -1.5, 0.0, 2.5, 4.0, 4.5, 3.5, 2.0, 0.5, -0.5]),
  EqPreset('Treble Booster', [-3.0, -2.0, -1.0, 0.0, 1.0, 2.0, 4.0, 6.0, 7.5, 8.5]),
  EqPreset('R&B Soul', [5.0, 4.5, 3.0, 1.0, 0.0, 1.5, 2.0, 2.5, 3.5, 4.0]),
  EqPreset('Podcast / Speech', [-4.0, -2.0, 0.5, 2.5, 4.0, 4.0, 3.0, 1.0, -1.0, -3.0]),
  EqPreset('Gaming / Footsteps', [-2.0, -1.0, 1.0, 2.0, 2.5, 3.5, 5.0, 6.0, 4.0, 2.0]),
  EqPreset('Movie Cinematic', [6.0, 5.0, 3.0, 1.0, 0.5, 1.5, 2.5, 3.5, 4.5, 5.0]),
];
