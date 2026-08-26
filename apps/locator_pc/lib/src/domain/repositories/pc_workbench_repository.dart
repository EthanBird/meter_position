import '../workbench_models.dart';

abstract interface class PcWorkbenchRepository {
  PcWorkbenchSnapshot readSnapshot();
}
