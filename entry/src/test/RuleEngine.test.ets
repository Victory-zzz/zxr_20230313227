import { describe, it, expect } from '@ohos/hypium';
import { DEFAULT_DEVICES, DeviceRules, DeviceState } from '../main/ets/model/DeviceModel';
import {
  ActionType, CompareOp, DEFAULT_RULES, LogicOp, Metric, Rule, RuleRules
} from '../main/ets/model/RuleModel';
import { EnvSnapshot } from '../main/ets/model/EnvModel';
import { RuleEngine } from '../main/ets/core/RuleEngine';
import { RunStatus } from '../main/ets/model/ExecutionModel';

function env(temperature: number, humidity: number, lux: number, occupied: boolean): EnvSnapshot {
  let snapshot: EnvSnapshot = {
    temperature: temperature, humidity: humidity, lux: lux, occupied: occupied, updatedAt: 0
  };
  return snapshot;
}

function devices(): DeviceState[] {
  return DeviceRules.cloneAll(DEFAULT_DEVICES);
}

function rules(): Rule[] {
  return RuleRules.cloneAll(DEFAULT_RULES);
}

function deviceById(list: DeviceState[], id: string): DeviceState {
  for (let i = 0; i < list.length; i++) {
    if (list[i].id === id) {
      return list[i];
    }
  }
  return list[0];
}

export default function ruleEngineTest() {
  describe('RuleEngineTest', () => {
    // 正常：高温场景命中"高温制冷"，空调开机并设定目标温度
    it('normal_highTemperature_triggersAcCooling', 0, () => {
      let result = RuleEngine.run(env(32.5, 62, 950, true), devices(), rules(), {
        now: 1000, scenarioId: 'S-SUMMER', scenarioName: '夏日午后'
      });
      expect(result.ok).assertTrue();
      let ac: DeviceState = deviceById(result.deviceStates, 'ac-01');
      expect(ac.power).assertTrue();
      expect(ac.targetTemp).assertEqual(26);
      expect(result.batch.scenarioName).assertEqual('夏日午后');
      expect(result.batch.steps[0].ruleId).assertEqual('R-001');
      expect(result.batch.steps[0].status).assertEqual(RunStatus.APPLIED);
    });

    // 正常：冬夜归寝同时命中 R-003 / R-004，主照明冲突由优先级决定
    it('normal_nightLowLux_conflictResolvedByPriority', 0, () => {
      let result = RuleEngine.run(env(9, 38, 15, true), devices(), rules(), {
        now: 2000, scenarioId: 'S-NIGHT', scenarioName: '冬夜归寝'
      });
      expect(result.ok).assertTrue();
      let light: DeviceState = deviceById(result.deviceStates, 'light-main');
      expect(light.power).assertTrue();
      expect(light.level).assertEqual(70);
      expect(result.batch.conflictCount).assertEqual(1);
      expect(result.batch.conflicts[0].winnerRuleId).assertEqual('R-003');
      expect(result.batch.conflicts[0].loserRuleId).assertEqual('R-004');
    });

    // 正常：无人场景按优先级 10 → 9 依次执行断电与关窗
    it('normal_away_executesInPriorityOrder', 0, () => {
      let result = RuleEngine.run(env(26, 55, 200, false), devices(), rules(), {
        now: 3000, scenarioId: 'S-EMPTY', scenarioName: '空寝无人'
      });
      expect(result.ok).assertTrue();
      expect(result.batch.steps[0].ruleId).assertEqual('R-002');
      expect(result.batch.steps[1].ruleId).assertEqual('R-006');
      expect(result.batch.steps[0].seq).assertEqual(1);
      expect(result.batch.steps[1].seq).assertEqual(2);
      expect(result.batch.triggeredRules).assertEqual(2);
    });

    // 边界：温度恰好等于阈值 28℃ 时 "≥" 仍需触发
    it('boundary_temperatureEquals28_triggers', 0, () => {
      let result = RuleEngine.run(env(28, 50, 900, true), devices(), rules(), {
        now: 4000, scenarioId: 'S-T', scenarioName: '边界28度'
      });
      expect(result.ok).assertTrue();
      let ac: DeviceState = deviceById(result.deviceStates, 'ac-01');
      expect(ac.power).assertTrue();
    });

    // 边界：27.5℃ 低于阈值，制冷规则不触发
    it('boundary_temperatureBelow28_notTriggered', 0, () => {
      let only: Rule[] = [];
      for (let i = 0; i < DEFAULT_RULES.length; i++) {
        if (DEFAULT_RULES[i].id === 'R-001') {
          only.push(RuleRules.clone(DEFAULT_RULES[i]));
        }
      }
      let result = RuleEngine.run(env(27.5, 50, 900, true), devices(), only, {
        now: 5000, scenarioId: 'S-T', scenarioName: '边界27.5度'
      });
      expect(result.ok).assertTrue();
      expect(result.batch.triggeredRules).assertEqual(0);
      expect(deviceById(result.deviceStates, 'ac-01').power).assertFalse();
    });

    // 边界：光照恰好 120lx 时 "< 120" 不成立，两条照明规则都不触发
    it('boundary_luxEquals120_notTriggered', 0, () => {
      let result = RuleEngine.run(env(20, 50, 120, true), devices(), rules(), {
        now: 6000, scenarioId: 'S-L', scenarioName: '边界120lx'
      });
      expect(result.ok).assertTrue();
      expect(result.batch.triggeredRules).assertEqual(0);
    });

    // 边界：档位动作超过 100 时被裁剪到上限
    it('boundary_levelOverflow_clampedTo100', 0, () => {
      let custom: Rule[] = [{
        id: 'R-901', name: '过亮测试', enabled: true, priority: 5, logic: LogicOp.AND,
        conditions: [{ metric: Metric.LUX, op: CompareOp.GT, value: 0 }],
        actions: [{ deviceId: 'light-main', type: ActionType.SET_LEVEL, value: 150 }],
        createdAt: 1, updatedAt: 1
      }];
      let result = RuleEngine.run(env(20, 50, 50, true), devices(), custom, {
        now: 7000, scenarioId: 'S-B', scenarioName: '边界裁剪'
      });
      expect(result.ok).assertTrue();
      expect(deviceById(result.deviceStates, 'light-main').level).assertEqual(100);
    });

    // 异常：温度不是有限数，引擎拒绝执行并保持设备原状
    it('exception_nanTemperature_rejected', 0, () => {
      let input: DeviceState[] = devices();
      let result = RuleEngine.run(env(Number.NaN, 50, 300, true), input, rules(), {
        now: 8000, scenarioId: 'S-E', scenarioName: '非法输入'
      });
      expect(result.ok).assertFalse();
      expect(result.errorCode).assertEqual('ENV_NOT_FINITE');
      expect(deviceById(result.deviceStates, 'ac-01').power).assertFalse();
    });

    // 异常：温度超出模拟范围，返回范围错误码
    it('exception_temperatureOutOfRange_rejected', 0, () => {
      let result = RuleEngine.run(env(60, 50, 300, true), devices(), rules(), {
        now: 9000, scenarioId: 'S-E', scenarioName: '超范围'
      });
      expect(result.ok).assertFalse();
      expect(result.errorCode).assertEqual('ENV_TEMP_RANGE');
      expect(result.errorMessage.length > 0).assertTrue();
    });

    // 异常：规则无有效条件时记为无效规则，不影响其他规则执行
    it('exception_emptyConditions_recordedAsInvalid', 0, () => {
      let custom: Rule[] = [{
        id: 'R-902', name: '空条件规则', enabled: true, priority: 7, logic: LogicOp.AND,
        conditions: [], actions: [{ deviceId: 'ac-01', type: ActionType.POWER_ON, value: 1 }],
        createdAt: 1, updatedAt: 1
      }];
      let result = RuleEngine.run(env(26, 50, 300, true), devices(), custom, {
        now: 10000, scenarioId: 'S-E', scenarioName: '空条件'
      });
      expect(result.ok).assertTrue();
      expect(result.batch.steps.length).assertEqual(1);
      expect(result.batch.steps[0].status).assertEqual(RunStatus.INVALID_RULE);
      expect(result.batch.changeCount).assertEqual(0);
    });

    // 异常：设备离线时动作跳过，状态为 DEVICE_OFFLINE
    it('exception_offlineDevice_skipped', 0, () => {
      let list: DeviceState[] = devices();
      for (let i = 0; i < list.length; i++) {
        if (list[i].id === 'ac-01') {
          list[i].online = false;
        }
      }
      let custom: Rule[] = [{
        id: 'R-903', name: '离线测试', enabled: true, priority: 6, logic: LogicOp.AND,
        conditions: [{ metric: Metric.TEMPERATURE, op: CompareOp.GTE, value: 20 }],
        actions: [{ deviceId: 'ac-01', type: ActionType.POWER_ON, value: 1 }],
        createdAt: 1, updatedAt: 1
      }];
      let result = RuleEngine.run(env(26, 50, 300, true), list, custom, {
        now: 11000, scenarioId: 'S-E', scenarioName: '离线'
      });
      expect(result.ok).assertTrue();
      expect(result.batch.steps[0].status).assertEqual(RunStatus.DEVICE_OFFLINE);
      expect(result.batch.changeCount).assertEqual(0);
    });

    // 正常：动作写入与当前状态一致时不产生变化，状态记为 NO_CHANGE
    it('normal_sameValue_noChange', 0, () => {
      let custom: Rule[] = [{
        id: 'R-904', name: '重复写入', enabled: true, priority: 6, logic: LogicOp.AND,
        conditions: [{ metric: Metric.LUX, op: CompareOp.GT, value: 0 }],
        actions: [{ deviceId: 'light-main', type: ActionType.SET_LEVEL, value: 70 }],
        createdAt: 1, updatedAt: 1
      }];
      let result = RuleEngine.run(env(20, 50, 100, true), devices(), custom, {
        now: 12000, scenarioId: 'S-N', scenarioName: '无变化'
      });
      expect(result.ok).assertTrue();
      expect(result.batch.steps[0].status).assertEqual(RunStatus.NO_CHANGE);
      expect(result.batch.changeCount).assertEqual(0);
    });
  });
}
