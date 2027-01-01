import '../content/models.dart';
import 'bits/model.dart';
import 'cache/model.dart';
import 'coherence/model.dart';
import 'congestion/model.dart';
import 'logic/model.dart';
import 'paging/model.dart';
import 'pipeline/model.dart';
import 'predictor/model.dart';
import 'scheduler/model.dart';
import 'speedup/model.dart';
import 'story/model.dart';
import 'tcp/model.dart';
import 'threads/model.dart';
import 'trace/model.dart';

/// Every simulation a pack may ask for, with the code that checks its config.
/// Plain Dart, shared by the app and the validator. To add a simulation, add
/// it here and give it a view in sim_view.dart.
final Map<String, SimCheck> simChecks = {
  'bits': BitsModel.fromConfig,
  'cache': CacheModel.fromConfig,
  'coherence': CoherenceModel.fromConfig,
  'congestion': CongestionModel.fromConfig,
  'logic': LogicModel.fromConfig,
  'paging': PagingModel.fromConfig,
  'pipeline': PipelineModel.fromConfig,
  'predictor': PredictorModel.fromConfig,
  'scheduler': SchedulerModel.fromConfig,
  'speedup': SpeedupModel.fromConfig,
  'story': StoryModel.fromConfig,
  'tcp': TcpModel.fromConfig,
  'threads': ThreadLabModel.fromConfig,
  'trace': TraceModel.fromConfig,
};
