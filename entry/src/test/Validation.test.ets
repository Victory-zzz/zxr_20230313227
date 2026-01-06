import { describe, it, expect } from '@ohos/hypium';
import { ErrorCode } from '../main/ets/common/constants/Constants';
import { EnvRules, EnvSnapshot } from '../main/ets/model/EnvModel';
import {
  ActionType, CompareOp, LogicOp, Metric, Rule, RuleCondition, RuleRules
} from '../main/ets/model/RuleModel';
import { ExecutionRules, RunStatus } from '../main/ets/model/ExecutionModel';

function validRule(): Rule {
  let rule: Rule = {
    id: 'R-800', name: '合法规则', enabled: true, priority: 6, logic: LogicOp.AND,
    conditions: [{ metric: Metric.TEMPERATURE, op: CompareOp.GTE, value: 28 }],
    actions: [{ deviceId: 'ac-01', type: ActionType.POWER_ON, value: 1 }],
    createdAt: 1, updatedAt: 1
  };
  return rule;
}

function env(temperature: number, humidity: number, lux: number): EnvSnapshot {
  let item: EnvSnapshot = {
    temperature: temperature, humidity: humidity, lux: lux, occupied: true, updatedAt: 0
  };
  return item;
}

export default function validationTest() {
  describe('ValidationTest', () => {
    // 正常：合法规则校验通过
    it('normal_validRule_passes', 0, () => {
      expect(RuleRules.validate(validRule())).assertEqual(ErrorCode.OK);
    });

    // 异常：名称为空 / 条件为空 / 优先级越界均被拦截
    it('exception_ruleValidation_rejectsBadInput', 0, () => {
      let noName: Rule = validRule();
      noName.name = '   ';
      expect(RuleRules.validate(noName)).assertEqual(ErrorCode.RULE_NAME_EMPTY);

      let noCondition: Rule = validRule();
      noCondition.conditions = [];
      expect(RuleRules.validate(noCondition)).assertEqual(ErrorCode.RULE_COND_EMPTY);

      let badPriority: Rule = validRule();
      badPriority.priority = 11;
      expect(RuleRules.validate(badPriority)).assertEqual(ErrorCode.RULE_PRIORITY_RANGE);
    });

    // 边界：条件数量上限为 3，4 个条件应被拒绝
    it('boundary_conditionLimit', 0, () => {
      let rule: Rule = validRule();
      let extra: RuleCondition[] = [];
      for (let i = 0; i < 4; i++) {
        extra.push({ metric: Metric.LUX, op: CompareOp.LT, value: 100 + i });
      }
      rule.conditions = extra;
      expect(RuleRules.validate(rule)).assertEqual(ErrorCode.RULE_COND_TOO_MANY);
    });

    // 边界：环境值裁剪到合法区间
    it('boundary_envClamp', 0, () => {
      let clamped: EnvSnapshot = EnvRules.clamp(env(100, -5, 5000));
      expect(clamped.temperature).assertEqual(EnvRules.TEMP_MAX);
      expect(clamped.humidity).assertEqual(EnvRules.HUMIDITY_MIN);
      expect(clamped.lux).assertEqual(EnvRules.LUX_MAX);
      let low: EnvSnapshot = EnvRules.clamp(env(-100, 200, -20));
      expect(low.temperature).assertEqual(EnvRules.TEMP_MIN);
      expect(low.humidity).assertEqual(EnvRules.HUMIDITY_MAX);
      expect(low.lux).assertEqual(EnvRules.LUX_MIN);
    });

    // 异常：湿度越界返回对应错误码
    it('exception_envValidateRange', 0, () => {
      expect(EnvRules.validate(env(26, 120, 300))).assertEqual(ErrorCode.ENV_HUMIDITY_RANGE);
      expect(EnvRules.validate(env(26, 50, -1))).assertEqual(ErrorCode.ENV_LUX_RANGE);
      expect(EnvRules.validate(env(26, 50, 300))).assertEqual(ErrorCode.OK);
    });

    // 正常：条件摘要文案与界面一致
    it('normal_conditionSummaryText', 0, () => {
      let rule: Rule = validRule();
      rule.conditions = [
        { metric: Metric.LUX, op: CompareOp.LT, value: 120 },
        { metric: Metric.OCCUPIED, op: CompareOp.EQ, value: 1 }
      ];
      expect(RuleRules.conditionSummary(rule)).assertEqual('光照 < 120lx 且 有人 = 是');
    });

    // 正常：执行状态文案与颜色映射
    it('normal_statusLabel', 0, () => {
      expect(ExecutionRules.statusLabel(RunStatus.APPLIED)).assertEqual('已执行');
      expect(ExecutionRules.statusLabel(RunStatus.CONFLICT_SKIPPED)).assertEqual('冲突跳过');
      expect(ExecutionRules.statusColor(RunStatus.DEVICE_OFFLINE)).assertEqual('#B45309');
    });
  });
}
