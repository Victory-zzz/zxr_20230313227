/**
 * 规则引擎：本项目的业务核心。
 *
 * 处理流程：
 * 1. 校验环境快照（非法输入直接返回错误码，不产生任何设备变更）；
 * 2. 过滤启用规则，按"优先级降序 → 创建时间升序 → 规则号升序"排序，保证执行顺序确定；
 * 3. 逐条求值条件，命中的规则按顺序执行动作；
 * 4. 同一设备同一字段被多条规则写入不同值时判定为冲突，先执行者（高优先级）获胜，
 *    后执行的动作被跳过并记录冲突；
 * 5. 所有步骤（含执行顺序、条件文本、设备前后状态、冲突说明）汇入 RunBatch。
 *
 * 引擎不访问 Preferences、RDB、UI 或系统时间，所有外部输入通过参数传入，
 * 因此可以在单元测试中完全复现任何一次演练。
 */
import { ErrorCode } from '../common/constants/Constants';
import { DeviceRules, DeviceState } from '../model/DeviceModel';
import { EnvRules, EnvSnapshot } from '../model/EnvModel';
import { ActionType, Rule, RuleAction, RuleRules } from '../model/RuleModel';
import {
  ChangeField, ConflictPair, DeviceChange, ExecutionStep, RunBatch, RunResult, RunStatus
} from '../model/ExecutionModel';
import { ConditionEvaluator } from './ConditionEvaluator';
import { ConflictResolver } from './ConflictResolver';

export interface EngineOptions {
  /** 演练时间戳，由调用方传入以保证测试可复现 */
  now: number;
  scenarioId: string;
  scenarioName: string;
}

/** 单个动作的写入结果 */
class ApplyOutcome {
  changed: boolean;
  change: DeviceChange;

  constructor(changed: boolean, change: DeviceChange) {
    this.changed = changed;
    this.change = change;
  }
}

export class RuleEngine {
  /**
   * 执行一次规则演练。
   * @param envInput 环境快照
   * @param devicesInput 当前设备状态（不会被修改，内部先深拷贝）
   * @param rulesInput 全部规则
   * @param options 时间与场景信息
   */
  static run(envInput: EnvSnapshot, devicesInput: DeviceState[], rulesInput: Rule[],
    options: EngineOptions): RunResult {
    let code: string = EnvRules.validate(envInput);
    if (code !== ErrorCode.OK) {
      return RuleEngine.failure(code, EnvRules.errorText(code), envInput, devicesInput, options);
    }
    let env: EnvSnapshot = EnvRules.clamp(envInput);
    let devices: DeviceState[] = DeviceRules.cloneAll(devicesInput);
    let states: Map<string, DeviceState> = new Map<string, DeviceState>();
    let names: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < devices.length; i++) {
      states.set(devices[i].id, devices[i]);
      names.set(devices[i].id, devices[i].name);
    }

    let queue: Rule[] = RuleEngine.sortRules(rulesInput);
    let owners: Map<string, string> = new Map<string, string>();
    let ownerValues: Map<string, number> = new Map<string, number>();
    let steps: ExecutionStep[] = [];
    let conflicts: ConflictPair[] = [];
    let seq: number = 0;
    let changeCount: number = 0;

    for (let i = 0; i < queue.length; i++) {
      let rule: Rule = queue[i];
      let ruleCode: string = RuleRules.validate(rule);
      if (ruleCode !== ErrorCode.OK) {
        let emptyChanges: DeviceChange[] = [];
        steps.push({
          seq: 0, ruleId: rule.id, ruleName: rule.name, priority: rule.priority,
          conditionText: RuleRules.conditionSummary(rule), status: RunStatus.INVALID_RULE,
          changes: emptyChanges, note: RuleRules.errorText(ruleCode)
        });
        continue;
      }
      if (!ConditionEvaluator.evaluateRule(rule, env)) {
        continue;
      }
      seq++;
      let changes: DeviceChange[] = [];
      let conflictSkipped: number = 0;
      let offlineSkipped: number = 0;
      let invalidAction: number = 0;

      for (let j = 0; j < rule.actions.length; j++) {
        let action: RuleAction = rule.actions[j];
        let device: DeviceState | undefined = states.get(action.deviceId);
        if (device === undefined) {
          invalidAction++;
          continue;
        }
        if (!RuleRules.supportsAction(device.type, action.type)) {
          invalidAction++;
          continue;
        }
        if (action.type === ActionType.SET_LEVEL || action.type === ActionType.SET_TEMP) {
          if (!Number.isFinite(action.value)) {
            invalidAction++;
            continue;
          }
        }
        if (!device.online) {
          offlineSkipped++;
          continue;
        }

        let field: ChangeField = ConflictResolver.fieldOf(action.type);
        let key: string = device.id + '#' + field;
        let nextValue: number = ConflictResolver.valueOf(action);
        let owner: string | undefined = owners.get(key);
        if (owner !== undefined && owner !== rule.id) {
          let prevValue: number | undefined = ownerValues.get(key);
          if (prevValue !== undefined && ConflictResolver.isConflictValue(prevValue, nextValue)) {
            conflicts.push({
              deviceId: device.id,
              deviceName: device.name,
              fieldText: ConflictResolver.fieldText(field),
              winnerRuleId: owner,
              loserRuleId: rule.id,
              winnerValue: RuleEngine.valueText(device.id, field, prevValue, names),
              loserValue: RuleEngine.valueText(device.id, field, nextValue, names)
            });
            conflictSkipped++;
            continue;
          }
        }

        let outcome: ApplyOutcome = RuleEngine.write(device, action, field);
        owners.set(key, rule.id);
        ownerValues.set(key, nextValue);
        if (outcome.changed) {
          changes.push(outcome.change);
          changeCount++;
        }
      }

      let status: RunStatus = RunStatus.NO_CHANGE;
      if (changes.length > 0) {
        status = RunStatus.APPLIED;
      } else if (conflictSkipped > 0) {
        status = RunStatus.CONFLICT_SKIPPED;
      } else if (offlineSkipped > 0) {
        status = RunStatus.DEVICE_OFFLINE;
      } else if (invalidAction > 0) {
        status = RunStatus.INVALID_RULE;
      }
      let note: string = '';
      if (conflictSkipped > 0) {
        note = '有 ' + conflictSkipped + ' 个动作与其他规则冲突，已按优先级跳过';
      } else if (offlineSkipped > 0) {
        note = '有 ' + offlineSkipped + ' 个动作因设备离线被跳过';
      } else if (invalidAction > 0) {
        note = '有 ' + invalidAction + ' 个动作不适用于目标设备';
      }
      steps.push({
        seq: seq, ruleId: rule.id, ruleName: rule.name, priority: rule.priority,
        conditionText: RuleRules.conditionSummary(rule), status: status,
        changes: changes, note: note
      });
    }

    let batch: RunBatch = {
      id: 'B' + options.now.toString(),
      scenarioId: options.scenarioId,
      scenarioName: options.scenarioName,
      env: EnvRules.clone(env),
      startedAt: options.now,
      totalRules: rulesInput.length,
      triggeredRules: seq,
      changeCount: changeCount,
      conflictCount: conflicts.length,
      conflicts: conflicts,
      steps: steps
    };
    let result: RunResult = {
      ok: true,
      errorCode: ErrorCode.OK,
      errorMessage: '',
      deviceStates: devices,
      batch: batch
    };
    return result;
  }

  /** 只保留启用规则，并按优先级、创建时间、规则号三级排序 */
  static sortRules(rules: Rule[]): Rule[] {
    let enabled: Rule[] = [];
    for (let i = 0; i < rules.length; i++) {
      if (rules[i].enabled) {
        enabled.push(RuleRules.clone(rules[i]));
      }
    }
    enabled.sort((a: Rule, b: Rule): number => {
      if (a.priority !== b.priority) {
        return b.priority - a.priority;
      }
      if (a.createdAt !== b.createdAt) {
        return a.createdAt < b.createdAt ? -1 : 1;
      }
      if (a.id === b.id) {
        return 0;
      }
      return a.id < b.id ? -1 : 1;
    });
    return enabled;
  }

  /** 把动作写入设备状态，返回变化描述；不改变设备身份信息 */
  private static write(device: DeviceState, action: RuleAction, field: ChangeField): ApplyOutcome {
    if (field === ChangeField.POWER) {
      let before: boolean = device.power;
      let after: boolean = action.type === ActionType.POWER_ON;
      device.power = after;
      let change: DeviceChange = {
        deviceId: device.id, deviceName: device.name, field: field,
        beforeText: before ? '开启' : '关闭', afterText: after ? '开启' : '关闭'
      };
      return new ApplyOutcome(before !== after, change);
    }
    if (field === ChangeField.TARGET_TEMP) {
      let beforeTemp: number = device.targetTemp;
      let afterTemp: number = DeviceRules.clampTemp(action.value);
      device.targetTemp = afterTemp;
      let change: DeviceChange = {
        deviceId: device.id, deviceName: device.name, field: field,
        beforeText: beforeTemp.toFixed(0) + '℃', afterText: afterTemp.toFixed(0) + '℃'
      };
      return new ApplyOutcome(beforeTemp !== afterTemp, change);
    }
    let beforeLevel: number = device.level;
    let afterLevel: number = DeviceRules.clampLevel(action.value);
    device.level = afterLevel;
    let change: DeviceChange = {
      deviceId: device.id, deviceName: device.name, field: field,
      beforeText: RuleEngine.levelText(device.type, beforeLevel),
      afterText: RuleEngine.levelText(device.type, afterLevel)
    };
    return new ApplyOutcome(beforeLevel !== afterLevel, change);
  }

  private static levelText(type: string, value: number): string {
    if (type === 'CURTAIN') {
      return '开合 ' + value.toFixed(0) + '%';
    }
    if (type === 'FAN') {
      return '风速 ' + Math.round(value / 25) + ' 档';
    }
    return '亮度 ' + value.toFixed(0) + '%';
  }

  private static valueText(deviceId: string, field: ChangeField, value: number,
    names: Map<string, string>): string {
    if (field === ChangeField.POWER) {
      return value >= 1 ? '开启' : '关闭';
    }
    return field === ChangeField.TARGET_TEMP ? value.toFixed(0) + '℃' : value.toFixed(0) + '%';
  }

  /** 环境非法时返回失败结果：设备状态保持不变，批次为空 */
  private static failure(code: string, message: string, envInput: EnvSnapshot, devicesInput: DeviceState[],
    options: EngineOptions): RunResult {
    let emptySteps: ExecutionStep[] = [];
    let batch: RunBatch = {
      id: 'B' + options.now.toString(),
      scenarioId: options.scenarioId,
      scenarioName: options.scenarioName,
      env: EnvRules.clone(envInput),
      startedAt: options.now,
      totalRules: 0,
      triggeredRules: 0,
      changeCount: 0,
      conflictCount: 0,
      conflicts: [],
      steps: emptySteps
    };
    let result: RunResult = {
      ok: false,
      errorCode: code,
      errorMessage: message,
      deviceStates: DeviceRules.cloneAll(devicesInput),
      batch: batch
    };
    return result;
  }
}
