/**
 * 冲突判定器。
 * 两条规则对同一台设备的同一个字段写入不同值时构成冲突；
 * 写入相同值（如都要求开机）不算冲突，属于重复但无害的控制。
 * 冲突的胜负由调用方（RuleEngine）按优先级顺序决定，本类只负责判定与文案。
 */
import { ChangeField } from '../model/ExecutionModel';
import { ActionType, RuleAction } from '../model/RuleModel';

export class ConflictResolver {
  static readonly EPS: number = 0.001;

  /** 动作作用在设备的哪个字段上 */
  static fieldOf(type: ActionType): ChangeField {
    if (type === ActionType.POWER_ON || type === ActionType.POWER_OFF) {
      return ChangeField.POWER;
    }
    if (type === ActionType.SET_TEMP) {
      return ChangeField.TARGET_TEMP;
    }
    return ChangeField.LEVEL;
  }

  static fieldText(field: ChangeField): string {
    if (field === ChangeField.POWER) {
      return '电源';
    }
    if (field === ChangeField.TARGET_TEMP) {
      return '目标温度';
    }
    return '档位';
  }

  /** 动作写入的目标值：电源类动作换算为 0/1 */
  static valueOf(action: RuleAction): number {
    if (action.type === ActionType.POWER_ON) {
      return 1;
    }
    if (action.type === ActionType.POWER_OFF) {
      return 0;
    }
    return action.value;
  }

  static isSameField(a: RuleAction, b: RuleAction): boolean {
    return a.deviceId === b.deviceId && ConflictResolver.fieldOf(a.type) === ConflictResolver.fieldOf(b.type);
  }

  static isConflictValue(prevValue: number, nextValue: number): boolean {
    return Math.abs(prevValue - nextValue) > ConflictResolver.EPS;
  }

  /** 直接比较两个动作是否冲突（同设备同字段不同目标值） */
  static isConflict(prev: RuleAction, next: RuleAction): boolean {
    if (!ConflictResolver.isSameField(prev, next)) {
      return false;
    }
    return ConflictResolver.isConflictValue(ConflictResolver.valueOf(prev), ConflictResolver.valueOf(next));
  }

  static describe(deviceName: string, field: ChangeField, winnerRuleId: string, loserRuleId: string,
    winnerValue: string, loserValue: string): string {
    return deviceName + '的' + ConflictResolver.fieldText(field) + '被 ' + winnerRuleId + '（' + winnerValue +
      '）与 ' + loserRuleId + '（' + loserValue + '）同时控制，按优先级保留前者';
  }
}
