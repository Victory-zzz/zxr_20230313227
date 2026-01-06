import { describe, it, expect } from '@ohos/hypium';
import { LabRepository, LabSnapshot } from '../main/ets/store/LabRepository';
import { MemoryLabStorage } from '../main/ets/store/KeyValueStore';
import { MemoryLogStore } from '../main/ets/store/LogStore';
import { LabConstants } from '../main/ets/common/constants/Constants';
import { DEFAULT_RULES, Rule, RuleRules } from '../main/ets/model/RuleModel';
import { EnvRules } from '../main/ets/model/EnvModel';
import { RunBatch } from '../main/ets/model/ExecutionModel';

function buildBatch(id: string, startedAt: number): RunBatch {
  let batch: RunBatch = {
    id: id,
    scenarioId: 'S-NIGHT',
    scenarioName: '冬夜归寝',
    env: EnvRules.defaultEnv(),
    startedAt: startedAt,
    totalRules: 6,
    triggeredRules: 2,
    changeCount: 3,
    conflictCount: 1,
    conflicts: [],
    steps: []
  };
  return batch;
}

export default function persistenceTest() {
  describe('PersistenceTest', () => {
    // 正常：首次启动写入默认数据，再次加载不重复初始化
    it('normal_firstLaunch_loadsDefaults', 0, () => {
      let storage = MemoryLabStorage.create();
      let repo = new LabRepository(storage, new MemoryLogStore());
      let snapshot: LabSnapshot = repo.load();
      expect(snapshot.rules.length).assertEqual(DEFAULT_RULES.length);
      expect(snapshot.devices.length).assertEqual(6);
      expect(snapshot.scenarios.length).assertEqual(3);
      expect(snapshot.recovered).assertFalse();
      expect(storage.read(LabConstants.KEY_SCHEMA)).assertEqual('1');
    });

    // 正常：修改规则后保存，重新创建仓库仍能读到修改结果
    it('normal_saveRules_reloadKeepsChanges', 0, async () => {
      let storage = MemoryLabStorage.create();
      let repo = new LabRepository(storage, new MemoryLogStore());
      let snapshot: LabSnapshot = repo.load();
      let next: Rule[] = RuleRules.cloneAll(snapshot.rules);
      next[0].name = '高温强制制冷';
      next[0].priority = 9;
      await repo.saveRules(next);

      let repo2 = new LabRepository(storage, new MemoryLogStore());
      let reloaded: LabSnapshot = repo2.load();
      expect(reloaded.rules[0].name).assertEqual('高温强制制冷');
      expect(reloaded.rules[0].priority).assertEqual(9);
    });

    // 正常：设备状态（电源、档位、温度）能完整往返
    it('normal_devices_roundTrip', 0, async () => {
      let storage = MemoryLabStorage.create();
      let repo = new LabRepository(storage, new MemoryLogStore());
      let snapshot: LabSnapshot = repo.load();
      snapshot.devices[2].power = true;
      snapshot.devices[2].targetTemp = 22;
      snapshot.devices[0].level = 35;
      await repo.saveDevices(snapshot.devices);

      let repo2 = new LabRepository(storage, new MemoryLogStore());
      let reloaded: LabSnapshot = repo2.load();
      expect(reloaded.devices[2].power).assertTrue();
      expect(reloaded.devices[2].targetTemp).assertEqual(22);
      expect(reloaded.devices[0].level).assertEqual(35);
    });

    // 异常：规则 JSON 损坏时回退默认规则并标记 recovered
    it('exception_corruptRules_fallbackToDefaults', 0, () => {
      let storage = MemoryLabStorage.create();
      storage.seed(LabConstants.KEY_SCHEMA, '1');
      storage.seed(LabConstants.KEY_RULES, '{"not":"an array"');
      let repo = new LabRepository(storage, new MemoryLogStore());
      let snapshot: LabSnapshot = repo.load();
      expect(snapshot.rules.length).assertEqual(DEFAULT_RULES.length);
      expect(snapshot.recovered).assertTrue();
    });

    // 异常：环境数据越界时回退默认值，避免界面拿到非法数值
    it('exception_envOutOfRange_fallback', 0, () => {
      let storage = MemoryLabStorage.create();
      storage.seed(LabConstants.KEY_SCHEMA, '1');
      storage.seed(LabConstants.KEY_ENV,
        '{"temperature":120,"humidity":50,"lux":300,"occupied":true,"updatedAt":0}');
      let repo = new LabRepository(storage, new MemoryLogStore());
      let snapshot: LabSnapshot = repo.load();
      expect(snapshot.env.temperature).assertEqual(EnvRules.defaultEnv().temperature);
      expect(snapshot.recovered).assertTrue();
    });

    // 正常：日志写入后按时间倒序读取
    it('normal_logs_appendAndQuery', 0, async () => {
      let logStore = new MemoryLogStore();
      let repo = new LabRepository(MemoryLabStorage.create(), logStore);
      await repo.appendLog(buildBatch('B1', 1000));
      await repo.appendLog(buildBatch('B2', 2000));
      let loaded: RunBatch[] = await repo.loadLogs(10);
      expect(loaded.length).assertEqual(2);
      expect(loaded[0].id).assertEqual('B2');
      expect(loaded[1].id).assertEqual('B1');
    });

    // 正常：清空日志后查询为空
    it('normal_logs_clear', 0, async () => {
      let logStore = new MemoryLogStore();
      let repo = new LabRepository(MemoryLabStorage.create(), logStore);
      await repo.appendLog(buildBatch('B1', 1000));
      await repo.clearLogs();
      let list: RunBatch[] = await repo.loadLogs(10);
      expect(list.length).assertEqual(0);
    });
  });
}
