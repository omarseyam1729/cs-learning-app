import '../../content/node.dart';

/// Amdahl: the same work on more cores. Gustafson: more work on more cores.
class SpeedupModel {
  SpeedupModel(this.law, this.parallel, this.cores);

  factory SpeedupModel.fromConfig(Node n) {
    final p = n.integer('parallel', or: 90), c = n.integer('cores', or: 8);
    if (p < 0 || p > 100) n.fail('parallel', 'should be a percentage');
    if (c < 1 || c > maxCores) n.fail('cores', 'should be from 1 to $maxCores');
    return SpeedupModel(n.oneOf('law', {'amdahl', 'gustafson'}, or: 'amdahl'), p, c);
  }

  static const maxCores = 64;
  final String law;

  /// Percent of the work that can be split.
  final int parallel, cores;

  double at(int cores, double percent) {
    final p = percent / 100;
    return law == 'amdahl' ? 1 / (1 - p + p / cores) : 1 - p + p * cores;
  }

  /// The most any number of cores can give, or null if there is no limit.
  double? limit(double percent) => law == 'amdahl' && percent < 100 ? 1 / (1 - percent / 100) : null;
}
