import { describe, it, expect } from '@ohos/hypium';
import { ConditionEvaluator } from '../main/ets/core/ConditionEvaluator';
import { EnvSnapshot } from '../main/ets/model/EnvModel';
import { CompareOp, LogicOp, Metric, Rule, RuleCondition } from '../main/ets/model/RuleModel';

function env(temperature: number, humidity: number, lux: number, occupied: boolean): EnvSnapshot {
  let snapshot: EnvSnapshot = {
    temperature: temperature, humidity: humidity, lux: lux, occupied: occupied, updatedAt: 0
  };
  return snapshot;
}

function condition(metric: Metric, op: CompareOp, value: number): RuleCondition {
  let item: RuleCondition = { metric: metric, op: op, value: value };
  return item;
}

function rule(logic: LogicOp, conditions: RuleCondition[]): Rule {
  let item: Rule = {
    id: 'R-T', name: '测试规则', enabled: true, priority: 5, logic: logic,
    conditions: conditions, actions: [], createdAt: 1, updatedAt: 1
  };
  return item;
}

export default function conditionEvaluatorTest() {
  describe('ConditionEvaluatorTest', () => {
    // 正常：五种比较运算的基本语义
    it('normal_compareOperators', 0, () => {
      expect(ConditionEvaluator.compare(28, CompareOp.GTE, 28)).assertTrue();
      expect(ConditionEvaluator.compare(27.9, CompareOp.GTE, 28)).assertFalse();
      expect(ConditionEvaluator.compare(30, CompareOp.GT, 28)).assertTrue();
      expect(ConditionEvaluator.compare(28, CompareOp.LTE, 28)).assertTrue();
      expect(ConditionEvaluator.compare(20, CompareOp.LT, 28)).assertTrue();
      expect(ConditionEvaluator.compare(1, CompareOp.EQ, 1)).assertTrue();
    });

    // 边界：浮点容差内视为相等
    it('boundary_floatEpsilon', 0, () => {
      expect(ConditionEvaluator.compare(26.5000001, CompareOp.EQ, 26.5)).assertTrue();
      expect(ConditionEvaluator.compare(26.51, CompareOp.EQ, 26.5)).assertFalse();
    });

    // 正常：AND 需要全部满足，OR 满足其一即可
    it('normal_andOrSemantics', 0, () => {
      let andRule = rule(LogicOp.AND, [
        condition(Metric.LUX, CompareOp.LT, 120),
        condition(Metric.OCCUPIED, CompareOp.EQ, 1)
      ]);
      expect(ConditionEvaluator.evaluateRule(andRule, env(20, 50, 80, true))).assertTrue();
      expect(ConditionEvaluator.evaluateRule(andRule, env(20, 50, 80, false))).assertFalse();

      let orRule = rule(LogicOp.OR, [
        condition(Metric.TEMPERATURE, CompareOp.GTE, 30),
        condition(Metric.HUMIDITY, CompareOp.GT, 80)
      ]);
      expect(ConditionEvaluator.evaluateRule(orRule, env(20, 85, 80, true))).assertTrue();
      expect(ConditionEvaluator.evaluateRule(orRule, env(20, 50, 80, true))).assertFalse();
    });

    // 异常：空条件组一律不成立，避免"无条件规则"误触发全部动作
    it('exception_emptyConditions_false', 0, () => {
      let empty = rule(LogicOp.AND, []);
      expect(ConditionEvaluator.evaluateRule(empty, env(26, 50, 300, true))).assertFalse();
    });

    // 正常：命中数量统计
    it('normal_matchedCount', 0, () => {
      let target = rule(LogicOp.AND, [
        condition(Metric.LUX, CompareOp.LT, 120),
        condition(Metric.OCCUPIED, CompareOp.EQ, 1),
        condition(Metric.HUMIDITY, CompareOp.GT, 80)
      ]);
      expect(ConditionEvaluator.matchedCount(target, env(20, 50, 80, true))).assertEqual(2);
    });
  });
}
