import '../content/models.dart';
import 'scheduler/model.dart';
import 'threads/model.dart';

/// Every simulation a pack may ask for, with the code that checks its config.
/// Plain Dart, shared by the app and the validator. To add a simulation, add
/// it here and give it a view in sim_view.dart.
final Map<String, SimCheck> simChecks = {'scheduler': SchedulerModel.fromConfig, 'threads': ThreadLabModel.fromConfig};
