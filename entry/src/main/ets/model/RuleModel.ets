/**
 * 自动化规则模型。
 * 一条规则 = 名称 + 优先级 + 条件组（AND/OR，1—3 个条件）+ 动作组（1—3 个动作）。
 * 条件只描述环境量，动作为"对某台设备的字段赋值"，两者都由枚举驱动，
 * 便于序列化、校验和界面下拉选择共用同一份元数据。
 */
import { ErrorCode, LabConstants } from '../common/constants/Constants';
import { DeviceType } from './DeviceModel';
import { EnvSnapshot, EnvRules } from './EnvModel';

/** 条件可读取的环境指标 */
export enum Metric {
  TEMPERATURE = 'TEMPERATURE',
  HUMIDITY = 'HUMIDITY',
  LUX = 'LUX',
  OCCUPIED = 'OCCUPIED'
}

/** 比较运算 */
export enum CompareOp {
  GT = 'GT',
  GTE = 'GTE',
  LT = 'LT',
  LTE = 'LTE',
  EQ = 'EQ'
}

/** 多条件之间的逻辑关系 */
export enum LogicOp {
  AND = 'AND',
  OR = 'OR'
}

/** 动作类型 */
export enum ActionType {
  POWER_ON = 'POWER_ON',
  POWER_OFF = 'POWER_OFF',
  SET_LEVEL = 'SET_LEVEL',
  SET_TEMP = 'SET_TEMP'
}

export interface RuleCondition {
  metric: Metric;
  op: CompareOp;
  value: number;
}

export interface RuleAction {
  deviceId: string;
  type: ActionType;
  /** SET_LEVEL / SET_TEMP 使用；电源类动作忽略该字段 */
  value: number;
}

export interface Rule {
  id: string;
  name: string;
  enabled: boolean;
  /** 数字越大越先执行，1—10 */
  priority: number;
  logic: LogicOp;
  conditions: RuleCondition[];
  actions: RuleAction[];
  createdAt: number;
  updatedAt: number;
}

export class RuleRules {
  static metricLabel(metric: Metric): string {
    if (metric === Metric.TEMPERATURE) {
      return '温度';
    }
    if (metric === Metric.HUMIDITY) {
      return '湿度';
    }
    if (metric === Metric.LUX) {
      return '光照';
    }
    return '有人';
  }

  static metricUnit(metric: Metric): string {
    if (metric === Metric.TEMPERATURE) {
      return '℃';
    }
    if (metric === Metric.HUMIDITY) {
      return '%';
    }
    if (metric === Metric.LUX) {
      return 'lx';
    }
    return '';
  }

  static metricValue(metric: Metric, env: EnvSnapshot): number {
    if (metric === Metric.TEMPERATURE) {
      return env.temperature;
    }
    if (metric === Metric.HUMIDITY) {
      return env.humidity;
    }
    if (metric === Metric.LUX) {
      return env.lux;
    }
    return env.occupied ? 1 : 0;
  }

  static opLabel(op: CompareOp): string {
    if (op === CompareOp.GT) {
      return '>';
    }
    if (op === CompareOp.GTE) {
      return '≥';
    }
    if (op === CompareOp.LT) {
      return '<';
    }
    if (op === CompareOp.LTE) {
      return '≤';
    }
    return '=';
  }

  static logicLabel(logic: LogicOp): string {
    return logic === LogicOp.AND ? '且' : '或';
  }

  static actionLabel(type: ActionType): string {
    if (type === ActionType.POWER_ON) {
      return '开机';
    }
    if (type === ActionType.POWER_OFF) {
      return '关机';
    }
    if (type === ActionType.SET_LEVEL) {
      return '设置档位';
    }
    return '设置温度';
  }

  /** 判断设备类型是否支持该动作，避免把"设置温度"写到照明设备上 */
  static supportsAction(type: DeviceType, action: ActionType): boolean {
    if (action === ActionType.POWER_ON || action === ActionType.POWER_OFF) {
      return true;
    }
    if (action === ActionType.SET_LEVEL) {
      return type === DeviceType.LIGHT || type === DeviceType.CURTAIN || type === DeviceType.FAN;
    }
    return type === DeviceType.AC;
  }

  static formatNumber(value: number): string {
    if (Math.abs(value - Math.round(value)) < 0.05) {
      return Math.round(value).toString();
    }
    return value.toFixed(1);
  }

  static conditionText(condition: RuleCondition): string {
    let label: string = RuleRules.metricLabel(condition.metric);
    if (condition.metric === Metric.OCCUPIED) {
      let text: string = condition.value >= 1 ? '是' : '否';
      return label + ' ' + RuleRules.opLabel(condition.op) + ' ' + text;
    }
    return label + ' ' + RuleRules.opLabel(condition.op) + ' ' + RuleRules.formatNumber(condition.value) +
      RuleRules.metricUnit(condition.metric);
  }

  static conditionSummary(rule: Rule): string {
    if (rule.conditions.length === 0) {
      return '无有效条件';
    }
    let parts: string[] = [];
    for (let i = 0; i < rule.conditions.length; i++) {
      parts.push(RuleRules.conditionText(rule.conditions[i]));
    }
    let divider: string = ' ' + RuleRules.logicLabel(rule.logic) + ' ';
    return parts.join(divider);
  }

  static actionText(action: RuleAction, deviceName: string, deviceType: DeviceType): string {
    if (action.type === ActionType.POWER_ON) {
      return deviceName + ' → 开机';
    }
    if (action.type === ActionType.POWER_OFF) {
      return deviceName + ' → 关机';
    }
    if (action.type === ActionType.SET_TEMP) {
      return deviceName + ' → ' + action.value.toFixed(0) + '℃';
    }
    if (deviceType === DeviceType.CURTAIN) {
      return deviceName + ' → 开合 ' + action.value.toFixed(0) + '%';
    }
    return deviceName + ' → 档位 ' + action.value.toFixed(0) + '%';
  }

  static actionSummary(rule: Rule, names: Map<string, string>, types: Map<string, DeviceType>): string {
    let parts: string[] = [];
    for (let i = 0; i < rule.actions.length; i++) {
      let action: RuleAction = rule.actions[i];
      let name: string = names.get(action.deviceId) === undefined ? action.deviceId : names.get(action.deviceId) as string;
      let type: DeviceType = types.get(action.deviceId) === undefined ? DeviceType.LIGHT : types.get(action.deviceId) as DeviceType;
      parts.push(RuleRules.actionText(action, name, type));
    }
    return parts.join('；');
  }

  static priorityText(priority: number): string {
    if (priority >= 9) {
      return 'P' + priority + ' 最高';
    }
    if (priority >= 7) {
      return 'P' + priority + ' 高';
    }
    if (priority >= 4) {
      return 'P' + priority + ' 中';
    }
    return 'P' + priority + ' 低';
  }

  /** 规则结构校验，返回错误码；空字符串表示合法 */
  static validate(rule: Rule): string {
    if (rule.name.trim().length === 0) {
      return ErrorCode.RULE_NAME_EMPTY;
    }
    if (rule.conditions.length === 0) {
      return ErrorCode.RULE_COND_EMPTY;
    }
    if (rule.conditions.length > LabConstants.MAX_CONDITIONS) {
      return ErrorCode.RULE_COND_TOO_MANY;
    }
    if (rule.actions.length === 0) {
      return ErrorCode.RULE_ACTION_EMPTY;
    }
    if (rule.priority < LabConstants.MIN_PRIORITY || rule.priority > LabConstants.MAX_PRIORITY) {
      return ErrorCode.RULE_PRIORITY_RANGE;
    }
    for (let i = 0; i < rule.conditions.length; i++) {
      let condition: RuleCondition = rule.conditions[i];
      if (condition.metric === Metric.OCCUPIED) {
        if (condition.value !== 0 && condition.value !== 1) {
          return ErrorCode.RULE_COND_EMPTY;
        }
      } else {
        let limit: number = RuleRules.metricMax(condition.metric);
        if (!Number.isFinite(condition.value) || condition.value < 0 || condition.value > limit) {
          return ErrorCode.RULE_COND_EMPTY;
        }
      }
    }
    return ErrorCode.OK;
  }

  static metricMax(metric: Metric): number {
    if (metric === Metric.TEMPERATURE) {
      return EnvRules.TEMP_MAX;
    }
    if (metric === Metric.HUMIDITY) {
      return EnvRules.HUMIDITY_MAX;
    }
    return EnvRules.LUX_MAX;
  }

  static errorText(code: string): string {
    if (code === ErrorCode.RULE_NAME_EMPTY) {
      return '规则名称不能为空';
    }
    if (code === ErrorCode.RULE_COND_EMPTY) {
      return '至少需要一个有效条件';
    }
    if (code === ErrorCode.RULE_COND_TOO_MANY) {
      return '条件数量不能超过 ' + LabConstants.MAX_CONDITIONS + ' 个';
    }
    if (code === ErrorCode.RULE_ACTION_EMPTY) {
      return '至少需要一个执行动作';
    }
    if (code === ErrorCode.RULE_PRIORITY_RANGE) {
      return '优先级必须在 1—10 之间';
    }
    if (code === ErrorCode.RULE_LIMIT) {
      return '规则数量已达上限 ' + LabConstants.MAX_RULES + ' 条';
    }
    return '规则不合法';
  }

  static clone(rule: Rule): Rule {
    let conditions: RuleCondition[] = [];
    for (let i = 0; i < rule.conditions.length; i++) {
      let c: RuleCondition = rule.conditions[i];
      conditions.push({ metric: c.metric, op: c.op, value: c.value });
    }
    let actions: RuleAction[] = [];
    for (let i = 0; i < rule.actions.length; i++) {
      let a: RuleAction = rule.actions[i];
      actions.push({ deviceId: a.deviceId, type: a.type, value: a.value });
    }
    let copy: Rule = {
      id: rule.id, name: rule.name, enabled: rule.enabled, priority: rule.priority,
      logic: rule.logic, conditions: conditions, actions: actions,
      createdAt: rule.createdAt, updatedAt: rule.updatedAt
    };
    return copy;
  }

  static cloneAll(rules: Rule[]): Rule[] {
    let list: Rule[] = [];
    for (let i = 0; i < rules.length; i++) {
      list.push(RuleRules.clone(rules[i]));
    }
    return list;
  }

  static createEmpty(now: number): Rule {
    let rule: Rule = {
      id: 'R-' + now.toString(),
      name: '',
      enabled: true,
      priority: LabConstants.DEFAULT_PRIORITY,
      logic: LogicOp.AND,
      conditions: [{ metric: Metric.TEMPERATURE, op: CompareOp.GTE, value: 28 }],
      actions: [{ deviceId: 'ac-01', type: ActionType.POWER_ON, value: 1 }],
      createdAt: now,
      updatedAt: now
    };
    return rule;
  }
}

/** 内置规则：5 条启用 + 1 条停用，其中 R-003 与 R-004 在"低照度 + 有人"场景下会争用主照明 */
export const DEFAULT_RULES: Rule[] = [
  {
    id: 'R-001', name: '高温制冷', enabled: true, priority: 8, logic: LogicOp.AND,
    conditions: [{ metric: Metric.TEMPERATURE, op: CompareOp.GTE, value: 28 }],
    actions: [
      { deviceId: 'ac-01', type: ActionType.POWER_ON, value: 1 },
      { deviceId: 'ac-01', type: ActionType.SET_TEMP, value: 26 }
    ],
    createdAt: 1767225601000, updatedAt: 1767225601000
  },
  {
    id: 'R-002', name: '无人节能断电', enabled: true, priority: 10, logic: LogicOp.AND,
    conditions: [{ metric: Metric.OCCUPIED, op: CompareOp.EQ, value: 0 }],
    actions: [
      { deviceId: 'light-main', type: ActionType.POWER_OFF, value: 0 },
      { deviceId: 'socket-01', type: ActionType.POWER_OFF, value: 0 },
      { deviceId: 'ac-01', type: ActionType.POWER_OFF, value: 0 }
    ],
    createdAt: 1767225602000, updatedAt: 1767225602000
  },
  {
    id: 'R-003', name: '归寝启明', enabled: true, priority: 6, logic: LogicOp.AND,
    conditions: [
      { metric: Metric.LUX, op: CompareOp.LT, value: 120 },
      { metric: Metric.OCCUPIED, op: CompareOp.EQ, value: 1 }
    ],
    actions: [
      { deviceId: 'light-main', type: ActionType.POWER_ON, value: 1 },
      { deviceId: 'light-main', type: ActionType.SET_LEVEL, value: 70 },
      { deviceId: 'light-desk', type: ActionType.POWER_ON, value: 1 }
    ],
    createdAt: 1767225603000, updatedAt: 1767225603000
  },
  {
    id: 'R-004', name: '夜间柔光', enabled: true, priority: 5, logic: LogicOp.AND,
    conditions: [
      { metric: Metric.LUX, op: CompareOp.LT, value: 60 },
      { metric: Metric.OCCUPIED, op: CompareOp.EQ, value: 1 }
    ],
    actions: [
      { deviceId: 'light-main', type: ActionType.SET_LEVEL, value: 25 },
      { deviceId: 'curtain-01', type: ActionType.POWER_OFF, value: 0 }
    ],
    createdAt: 1767225604000, updatedAt: 1767225604000
  },
  {
    id: 'R-005', name: '潮湿置换通风', enabled: false, priority: 4, logic: LogicOp.OR,
    conditions: [{ metric: Metric.HUMIDITY, op: CompareOp.GT, value: 70 }],
    actions: [
      { deviceId: 'fan-01', type: ActionType.POWER_ON, value: 1 },
      { deviceId: 'fan-01', type: ActionType.SET_LEVEL, value: 75 }
    ],
    createdAt: 1767225605000, updatedAt: 1767225605000
  },
  {
    id: 'R-006', name: '离寝关窗', enabled: true, priority: 9, logic: LogicOp.AND,
    conditions: [{ metric: Metric.OCCUPIED, op: CompareOp.EQ, value: 0 }],
    actions: [{ deviceId: 'curtain-01', type: ActionType.SET_LEVEL, value: 0 }],
    createdAt: 1767225606000, updatedAt: 1767225606000
  }
];
