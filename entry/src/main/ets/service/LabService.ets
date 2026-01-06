/**
 * 应用服务层：把"仓库 + 引擎"组合成页面可调用的业务接口。
 * 页面不直接接触 Preferences / RDB / RuleEngine，只调用本类的方法并接收结果，
 * 从而让界面代码保持简单，也让核心流程可以被单独测试。
 */
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LabConstants } from '../common/constants/Constants';
import { DeviceState } from '../model/DeviceModel';
import { EnvSnapshot } from '../model/EnvModel';
import { Rule } from '../model/RuleModel';
import { EnvScenario } from '../model/ScenarioModel';
import { RunBatch, RunResult } from '../model/ExecutionModel';
import { LabRepository, LabSnapshot } from '../store/LabRepository';
import { PreferencesLabStorage } from '../store/PreferencesStore';
import { LogStore, MemoryLogStore, RdbLogStore } from '../store/LogStore';
import { RuleEngine } from '../core/RuleEngine';

const DOMAIN: number = 0x1A03;
const TAG: string = 'LinkLabService';

export class LabService {
  private repo: LabRepository;
  private current: LabSnapshot;

  private constructor(repo: LabRepository, snapshot: LabSnapshot) {
    this.repo = repo;
    this.current = snapshot;
  }

  /** 打开 Preferences 与 RDB；日志库打不开时降级为内存存储，保证主流程可用 */
  static async create(context: common.Context): Promise<LabService> {
    let storage: PreferencesLabStorage = await PreferencesLabStorage.open(context);
    let logStore: LogStore;
    try {
      logStore = await RdbLogStore.open(context);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'rdb open failed, fallback to memory: %{public}s', JSON.stringify(err));
      logStore = new MemoryLogStore();
    }
    let repo: LabRepository = new LabRepository(storage, logStore);
    let snapshot: LabSnapshot = repo.load();
    return new LabService(repo, snapshot);
  }

  snapshot(): LabSnapshot {
    return this.current;
  }

  isRecovered(): boolean {
    return this.current.recovered;
  }

  /** 执行一次演练：引擎计算 → 更新设备 → 写入日志（日志失败不影响结果） */
  async run(env: EnvSnapshot, scenarioId: string, scenarioName: string): Promise<RunResult> {
    let now: number = Date.now();
    let result: RunResult = RuleEngine.run(env, this.current.devices, this.current.rules, {
      now: now,
      scenarioId: scenarioId,
      scenarioName: scenarioName
    });
    if (result.ok) {
      this.current.devices = result.deviceStates;
      try {
        await this.repo.saveDevices(this.current.devices);
        await this.repo.appendLog(result.batch);
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'persist run failed: %{public}s', JSON.stringify(err));
        result.errorMessage = '演练已完成，但本地保存失败';
      }
    }
    return result;
  }

  async saveRules(rules: Rule[]): Promise<void> {
    await this.repo.saveRules(rules);
    this.current.rules = rules;
  }

  async saveDevices(devices: DeviceState[]): Promise<void> {
    await this.repo.saveDevices(devices);
    this.current.devices = devices;
  }

  async saveEnv(env: EnvSnapshot): Promise<void> {
    await this.repo.saveEnv(env);
    this.current.env = env;
  }

  async saveScenarios(scenarios: EnvScenario[]): Promise<void> {
    await this.repo.saveScenarios(scenarios);
    this.current.scenarios = scenarios;
  }

  async loadLogs(limit: number): Promise<RunBatch[]> {
    try {
      return await this.repo.loadLogs(limit);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'load logs failed: %{public}s', JSON.stringify(err));
      return [];
    }
  }

  async clearLogs(): Promise<void> {
    await this.repo.clearLogs();
  }

  /** 生成下一个规则号，避免删除后编号重复 */
  nextRuleId(rules: Rule[]): string {
    let max: number = 0;
    for (let i = 0; i < rules.length; i++) {
      let id: string = rules[i].id;
      if (id.startsWith('R-')) {
        let value: number = Number(id.substring(2));
        if (Number.isFinite(value) && value > max) {
          max = value;
        }
      }
    }
    let next: number = max + 1;
    let text: string = next.toString();
    while (text.length < 3) {
      text = '0' + text;
    }
    return 'R-' + text;
  }

  static logLimit(): number {
    return LabConstants.MAX_LOG_BATCH;
  }
}
