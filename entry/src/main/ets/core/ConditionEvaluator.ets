/**
 * 条件求值器。
 * 只做纯函数计算：输入条件与环境快照，输出布尔值，不依赖任何界面或存储，
 * 因此可以在 Local Unit 测试中直接构造输入验证边界值。
 */
import { EnvSnapshot } from '../model/EnvModel';
import { CompareOp, LogicOp, Rule, RuleCondition, RuleRules } from '../model/RuleModel';

export class ConditionEvaluator {
  /** 浮点比较容差，避免 26.500000001 之类的精度问题导致相等判断失效 */
  static readonly EPS: number = 0.001;

  static compare(left: number, op: CompareOp, right: number): boolean {
    if (op === CompareOp.GT) {
      return left > right;
    }
    if (op === CompareOp.GTE) {
      return left >= right;
    }
    if (op === CompareOp.LT) {
      return left < right;
    }
    if (op === CompareOp.LTE) {
      return left <= right;
    }
    return Math.abs(left - right) <= ConditionEvaluator.EPS;
  }

  static evaluate(condition: RuleCondition, env: EnvSnapshot): boolean {
    let actual: number = RuleRules.metricValue(condition.metric, env);
    return ConditionEvaluator.compare(actual, condition.op, condition.value);
  }

  /** 按规则的 AND / OR 逻辑组合全部条件；空条件组一律视为不成立 */
  static evaluateRule(rule: Rule, env: EnvSnapshot): boolean {
    if (rule.conditions.length === 0) {
      return false;
    }
    if (rule.logic === LogicOp.OR) {
      for (let i = 0; i < rule.conditions.length; i++) {
        if (ConditionEvaluator.evaluate(rule.conditions[i], env)) {
          return true;
        }
      }
      return false;
    }
    for (let i = 0; i < rule.conditions.length; i++) {
      if (!ConditionEvaluator.evaluate(rule.conditions[i], env)) {
        return false;
      }
    }
    return true;
  }

  /** 命中条件的数量，用于界面展示"2/2 条件命中" */
  static matchedCount(rule: Rule, env: EnvSnapshot): number {
    let count: number = 0;
    for (let i = 0; i < rule.conditions.length; i++) {
      if (ConditionEvaluator.evaluate(rule.conditions[i], env)) {
        count++;
      }
    }
    return count;
  }
}
