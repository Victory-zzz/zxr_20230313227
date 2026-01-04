/**
 * 执行结果模型。
 * 一次"演练"产生一个 RunBatch，内部按执行顺序保存若干 ExecutionStep；
 * 每一步记录触发条件文本、状态、设备变化列表与冲突说明，可直接落库、回放与展示。
 */
import { DeviceState } from './DeviceModel';
import { EnvSnapshot } from './EnvModel';

export enum RunStatus {
  APPLIED = 'APPLIED',
  NO_CHANGE = 'NO_CHANGE',
  CONFLICT_SKIPPED = 'CONFLICT_SKIPPED',
  DEVICE_OFFLINE = 'DEVICE_OFFLINE',
  INVALID_RULE = 'INVALID_RULE'
}

export enum ChangeField {
  POWER = 'POWER',
  LEVEL = 'LEVEL',
  TARGET_TEMP = 'TARGET_TEMP'
}

export interface DeviceChange {
  deviceId: string;
  deviceName: string;
  field: ChangeField;
  beforeText: string;
  afterText: string;
}

export interface ExecutionStep {
  /** 执行顺序，从 1 开始；无效规则不占用序号 */
  seq: number;
  ruleId: string;
  ruleName: string;
  priority: number;
  conditionText: string;
  status: RunStatus;
  changes: DeviceChange[];
  note: string;
}

export interface ConflictPair {
  deviceId: string;
  deviceName: string;
  fieldText: string;
  winnerRuleId: string;
  loserRuleId: string;
  winnerValue: string;
  loserValue: string;
}

export interface RunBatch {
  id: string;
  scenarioId: string;
  scenarioName: string;
  env: EnvSnapshot;
  startedAt: number;
  totalRules: number;
  triggeredRules: number;
  changeCount: number;
  conflictCount: number;
  conflicts: ConflictPair[];
  steps: ExecutionStep[];
}

export interface RunResult {
  ok: boolean;
  errorCode: string;
  errorMessage: string;
  /** 演练后的设备状态快照（失败时返回原状态的副本） */
  deviceStates: DeviceState[];
  batch: RunBatch;
}

export class ExecutionRules {
  static statusLabel(status: RunStatus): string {
    if (status === RunStatus.APPLIED) {
      return '已执行';
    }
    if (status === RunStatus.NO_CHANGE) {
      return '无需变更';
    }
    if (status === RunStatus.CONFLICT_SKIPPED) {
      return '冲突跳过';
    }
    if (status === RunStatus.DEVICE_OFFLINE) {
      return '设备离线';
    }
    return '规则无效';
  }

  static statusColor(status: RunStatus): string {
    if (status === RunStatus.APPLIED) {
      return '#1B8A5A';
    }
    if (status === RunStatus.NO_CHANGE) {
      return '#7A7A7A';
    }
    if (status === RunStatus.CONFLICT_SKIPPED) {
      return '#C2410C';
    }
    if (status === RunStatus.DEVICE_OFFLINE) {
      return '#B45309';
    }
    return '#B91C1C';
  }

  static changeText(change: DeviceChange): string {
    return change.deviceName + '：' + change.beforeText + ' → ' + change.afterText;
  }

  static batchSummary(batch: RunBatch): string {
    return '触发 ' + batch.triggeredRules + ' 条规则，修改 ' + batch.changeCount + ' 项设备状态，冲突 ' +
      batch.conflictCount + ' 处';
  }
}
