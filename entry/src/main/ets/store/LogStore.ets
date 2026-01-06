/**
 * 执行日志存储。
 * 日志属于"多批次 + 每批多步骤"的结构化数据，使用关系型数据库落盘：
 * run_batch 保存一次演练的汇总信息，run_step 保存每一步的执行顺序、条件、状态与设备变化。
 * 通过 LogStore 接口隔离，单元测试可用 MemoryLogStore 验证写入与读取。
 */
import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LabConstants } from '../common/constants/Constants';
import { ConflictPair, DeviceChange, ExecutionStep, RunBatch, RunStatus } from '../model/ExecutionModel';
import { EnvSnapshot, EnvRules } from '../model/EnvModel';

const DOMAIN: number = 0x1A02;
const TAG: string = 'LinkLabLog';

const CREATE_BATCH: string = 'CREATE TABLE IF NOT EXISTS run_batch (' +
  'id TEXT PRIMARY KEY, scenario_id TEXT, scenario_name TEXT, env_json TEXT, started_at INTEGER, ' +
  'total_rules INTEGER, triggered_rules INTEGER, change_count INTEGER, conflict_count INTEGER, ' +
  'conflicts_json TEXT DEFAULT \'[]\')';

const CREATE_STEP: string = 'CREATE TABLE IF NOT EXISTS run_step (' +
  'row_id INTEGER PRIMARY KEY AUTOINCREMENT, batch_id TEXT, seq INTEGER, rule_id TEXT, rule_name TEXT, ' +
  'priority INTEGER, condition_text TEXT, status TEXT, changes_json TEXT, note TEXT)';

export interface LogStore {
  append(batch: RunBatch): Promise<void>;
  queryRecent(limit: number): Promise<RunBatch[]>;
  clear(): Promise<void>;
}

/** 内存实现：用于单元测试与无数据库环境下的降级 */
export class MemoryLogStore implements LogStore {
  private items: RunBatch[] = [];

  async append(batch: RunBatch): Promise<void> {
    this.items.unshift(batch);
    if (this.items.length > LabConstants.MAX_LOG_BATCH) {
      this.items.pop();
    }
    await Promise.resolve();
  }

  async queryRecent(limit: number): Promise<RunBatch[]> {
    await Promise.resolve();
    return this.items.slice(0, limit);
  }

  async clear(): Promise<void> {
    this.items = [];
    await Promise.resolve();
  }
}

export class RdbLogStore implements LogStore {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  static async open(context: common.Context): Promise<RdbLogStore> {
    let config: relationalStore.StoreConfig = {
      name: LabConstants.DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    let store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
    await store.executeSql(CREATE_BATCH);
    await store.executeSql(CREATE_STEP);
    // 兼容旧版本数据库：早期表结构没有 conflicts_json 列，补列失败说明已存在
    try {
      await store.executeSql('ALTER TABLE run_batch ADD COLUMN conflicts_json TEXT DEFAULT \'[]\'');
    } catch (err) {
      // 列已存在，忽略
    }
    return new RdbLogStore(store);
  }

  /** 写入一个批次及其全部步骤；任一步失败则整体抛出，由调用方提示 */
  async append(batch: RunBatch): Promise<void> {
    let envJson: string = JSON.stringify(batch.env);
    let batchValues: relationalStore.ValuesBucket = {
      'id': batch.id,
      'scenario_id': batch.scenarioId,
      'scenario_name': batch.scenarioName,
      'env_json': envJson,
      'started_at': batch.startedAt,
      'total_rules': batch.totalRules,
      'triggered_rules': batch.triggeredRules,
      'change_count': batch.changeCount,
      'conflict_count': batch.conflictCount,
      'conflicts_json': JSON.stringify(batch.conflicts)
    };
    await this.store.insert('run_batch', batchValues);
    for (let i = 0; i < batch.steps.length; i++) {
      let step: ExecutionStep = batch.steps[i];
      let stepValues: relationalStore.ValuesBucket = {
        'batch_id': batch.id,
        'seq': step.seq,
        'rule_id': step.ruleId,
        'rule_name': step.ruleName,
        'priority': step.priority,
        'condition_text': step.conditionText,
        'status': step.status,
        'changes_json': JSON.stringify(step.changes),
        'note': step.note
      };
      await this.store.insert('run_step', stepValues);
    }
  }

  async queryRecent(limit: number): Promise<RunBatch[]> {
    let result: RunBatch[] = [];
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await this.store.querySql(
        'SELECT id, scenario_id, scenario_name, env_json, started_at, total_rules, ' +
          'triggered_rules, change_count, conflict_count, conflicts_json FROM run_batch ' +
          'ORDER BY started_at DESC LIMIT ?', [limit]);
      while (rs.goToNextRow()) {
        let batch: RunBatch = RdbLogStore.readBatch(rs);
        batch.steps = await this.querySteps(batch.id);
        result.push(batch);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'query failed: %{public}s', JSON.stringify(err));
    } finally {
      if (rs !== null) {
        rs.close();
      }
    }
    return result;
  }

  async clear(): Promise<void> {
    await this.store.executeSql('DELETE FROM run_step');
    await this.store.executeSql('DELETE FROM run_batch');
  }

  private async querySteps(batchId: string): Promise<ExecutionStep[]> {
    let steps: ExecutionStep[] = [];
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await this.store.querySql(
        'SELECT seq, rule_id, rule_name, priority, condition_text, status, changes_json, note ' +
          'FROM run_step WHERE batch_id = ? ORDER BY seq ASC, row_id ASC', [batchId]);
      while (rs.goToNextRow()) {
        let changes: DeviceChange[] = [];
        let changesJson: string = rs.getString(rs.getColumnIndex('changes_json'));
        if (changesJson.length > 0) {
          try {
            changes = JSON.parse(changesJson) as DeviceChange[];
          } catch (err) {
            changes = [];
          }
        }
        let step: ExecutionStep = {
          seq: rs.getLong(rs.getColumnIndex('seq')),
          ruleId: rs.getString(rs.getColumnIndex('rule_id')),
          ruleName: rs.getString(rs.getColumnIndex('rule_name')),
          priority: rs.getLong(rs.getColumnIndex('priority')),
          conditionText: rs.getString(rs.getColumnIndex('condition_text')),
          status: RdbLogStore.toStatus(rs.getString(rs.getColumnIndex('status'))),
          changes: changes,
          note: rs.getString(rs.getColumnIndex('note'))
        };
        steps.push(step);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'query steps failed: %{public}s', JSON.stringify(err));
    } finally {
      if (rs !== null) {
        rs.close();
      }
    }
    return steps;
  }

  private static readBatch(rs: relationalStore.ResultSet): RunBatch {
    let env: EnvSnapshot = EnvRules.defaultEnv();
    let envJson: string = rs.getString(rs.getColumnIndex('env_json'));
    if (envJson.length > 0) {
      try {
        env = JSON.parse(envJson) as EnvSnapshot;
      } catch (err) {
        env = EnvRules.defaultEnv();
      }
    }
    let batch: RunBatch = {
      id: rs.getString(rs.getColumnIndex('id')),
      scenarioId: rs.getString(rs.getColumnIndex('scenario_id')),
      scenarioName: rs.getString(rs.getColumnIndex('scenario_name')),
      env: env,
      startedAt: rs.getLong(rs.getColumnIndex('started_at')),
      totalRules: rs.getLong(rs.getColumnIndex('total_rules')),
      triggeredRules: rs.getLong(rs.getColumnIndex('triggered_rules')),
      changeCount: rs.getLong(rs.getColumnIndex('change_count')),
      conflictCount: rs.getLong(rs.getColumnIndex('conflict_count')),
      conflicts: RdbLogStore.readConflicts(rs.getString(rs.getColumnIndex('conflicts_json'))),
      steps: []
    };
    return batch;
  }

  private static readConflicts(text: string): ConflictPair[] {
    if (text === undefined || text === null || text.length === 0) {
      return [];
    }
    try {
      let list: ConflictPair[] = JSON.parse(text) as ConflictPair[];
      return Array.isArray(list) ? list : [];
    } catch (err) {
      return [];
    }
  }

  private static toStatus(text: string): RunStatus {
    if (text === RunStatus.APPLIED) {
      return RunStatus.APPLIED;
    }
    if (text === RunStatus.NO_CHANGE) {
      return RunStatus.NO_CHANGE;
    }
    if (text === RunStatus.CONFLICT_SKIPPED) {
      return RunStatus.CONFLICT_SKIPPED;
    }
    if (text === RunStatus.DEVICE_OFFLINE) {
      return RunStatus.DEVICE_OFFLINE;
    }
    return RunStatus.INVALID_RULE;
  }
}
