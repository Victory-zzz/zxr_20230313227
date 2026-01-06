import { describe, it, expect } from '@ohos/hypium';
import { ConflictResolver } from '../main/ets/core/ConflictResolver';
import { ChangeField } from '../main/ets/model/ExecutionModel';
import { ActionType, RuleAction } from '../main/ets/model/RuleModel';

function action(deviceId: string, type: ActionType, value: number): RuleAction {
  let item: RuleAction = { deviceId: deviceId, type: type, value: value };
  return item;
}

export default function conflictResolverTest() {
  describe('ConflictResolverTest', () => {
    // 正常：动作类型映射到设备字段
    it('normal_fieldMapping', 0, () => {
      expect(ConflictResolver.fieldOf(ActionType.POWER_ON)).assertEqual(ChangeField.POWER);
      expect(ConflictResolver.fieldOf(ActionType.POWER_OFF)).assertEqual(ChangeField.POWER);
      expect(ConflictResolver.fieldOf(ActionType.SET_LEVEL)).assertEqual(ChangeField.LEVEL);
      expect(ConflictResolver.fieldOf(ActionType.SET_TEMP)).assertEqual(ChangeField.TARGET_TEMP);
    });

    // 正常：电源动作换算成 0/1，数值动作用自身取值
    it('normal_valueMapping', 0, () => {
      expect(ConflictResolver.valueOf(action('light-main', ActionType.POWER_ON, 0))).assertEqual(1);
      expect(ConflictResolver.valueOf(action('light-main', ActionType.POWER_OFF, 1))).assertEqual(0);
      expect(ConflictResolver.valueOf(action('light-main', ActionType.SET_LEVEL, 70))).assertEqual(70);
    });

    // 正常：同设备同字段不同目标值判定为冲突
    it('normal_conflictDetected', 0, () => {
      let high = action('light-main', ActionType.SET_LEVEL, 70);
      let low = action('light-main', ActionType.SET_LEVEL, 25);
      expect(ConflictResolver.isConflict(high, low)).assertTrue();
      expect(ConflictResolver.isConflict(high, action('light-main', ActionType.SET_LEVEL, 70))).assertFalse();
    });

    // 边界：不同设备的同一字段不构成冲突
    it('boundary_differentDevice_noConflict', 0, () => {
      let a = action('light-main', ActionType.SET_LEVEL, 70);
      let b = action('light-desk', ActionType.SET_LEVEL, 25);
      expect(ConflictResolver.isSameField(a, b)).assertFalse();
      expect(ConflictResolver.isConflict(a, b)).assertFalse();
    });

    // 边界：同设备不同字段不构成冲突
    it('boundary_differentField_noConflict', 0, () => {
      let power = action('ac-01', ActionType.POWER_ON, 1);
      let temp = action('ac-01', ActionType.SET_TEMP, 26);
      expect(ConflictResolver.isConflict(power, temp)).assertFalse();
    });

    // 边界：浮点容差内的差异不算冲突
    it('boundary_epsilonTolerance', 0, () => {
      expect(ConflictResolver.isConflictValue(70, 70.0005)).assertFalse();
      expect(ConflictResolver.isConflictValue(70, 70.5)).assertTrue();
    });

    // 正常：冲突说明包含设备、字段与胜负规则
    it('normal_describeText', 0, () => {
      let text: string = ConflictResolver.describe('主照明', ChangeField.LEVEL, 'R-003', 'R-004', '70', '25');
      expect(text.includes('R-003')).assertTrue();
      expect(text.includes('R-004')).assertTrue();
      expect(text.includes('主照明')).assertTrue();
    });
  });
}
