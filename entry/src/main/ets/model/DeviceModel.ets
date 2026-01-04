/**
 * 设备领域模型。
 * 采用"统一状态结构 + 类型能力表"的建模方式：所有设备共享 power/level/targetTemp 三个
 * 状态字段，由 DeviceRules 根据设备类型决定哪些字段有效、取值范围如何，
 * 从而让规则动作、持久化与界面渲染共用一套数据结构。
 */
export enum DeviceType {
  LIGHT = 'LIGHT',
  AC = 'AC',
  CURTAIN = 'CURTAIN',
  SOCKET = 'SOCKET',
  FAN = 'FAN'
}

export interface DeviceState {
  id: string;
  name: string;
  type: DeviceType;
  room: string;
  /** 电源开关 */
  power: boolean;
  /** 亮度 / 开合度 / 风速档位，0—100 */
  level: number;
  /** 空调目标温度，16—30 ℃，其他设备忽略 */
  targetTemp: number;
  /** 设备在线状态，离线设备的动作会被跳过 */
  online: boolean;
}

/** 设备能力与取值约束 */
export class DeviceRules {
  static readonly LEVEL_MIN: number = 0;
  static readonly LEVEL_MAX: number = 100;
  static readonly TEMP_MIN: number = 16;
  static readonly TEMP_MAX: number = 30;

  static supportsLevel(type: DeviceType): boolean {
    return type === DeviceType.LIGHT || type === DeviceType.CURTAIN || type === DeviceType.FAN;
  }

  static supportsTemp(type: DeviceType): boolean {
    return type === DeviceType.AC;
  }

  static clamp(value: number, min: number, max: number): number {
    if (value < min) {
      return min;
    }
    if (value > max) {
      return max;
    }
    return value;
  }

  static clampLevel(value: number): number {
    return DeviceRules.clamp(value, DeviceRules.LEVEL_MIN, DeviceRules.LEVEL_MAX);
  }

  static clampTemp(value: number): number {
    return DeviceRules.clamp(value, DeviceRules.TEMP_MIN, DeviceRules.TEMP_MAX);
  }

  static typeLabel(type: DeviceType): string {
    if (type === DeviceType.LIGHT) {
      return '照明';
    }
    if (type === DeviceType.AC) {
      return '空调';
    }
    if (type === DeviceType.CURTAIN) {
      return '窗帘';
    }
    if (type === DeviceType.SOCKET) {
      return '插座';
    }
    return '风扇';
  }

  static icon(type: DeviceType): string {
    if (type === DeviceType.LIGHT) {
      return '💡';
    }
    if (type === DeviceType.AC) {
      return '❄';
    }
    if (type === DeviceType.CURTAIN) {
      return '🪟';
    }
    if (type === DeviceType.SOCKET) {
      return '🔌';
    }
    return '🌀';
  }

  /** 设备状态的一行摘要，用于列表副标题 */
  static stateText(device: DeviceState): string {
    if (!device.online) {
      return '离线';
    }
    if (!device.power) {
      return '已关闭';
    }
    if (device.type === DeviceType.AC) {
      return '制冷中 · 目标 ' + device.targetTemp.toFixed(0) + '℃';
    }
    if (device.type === DeviceType.CURTAIN) {
      return '开合度 ' + device.level.toFixed(0) + '%';
    }
    if (device.type === DeviceType.FAN) {
      return '风速 ' + (device.level / 25).toFixed(0) + ' 档';
    }
    if (device.type === DeviceType.SOCKET) {
      return '通电中';
    }
    return '亮度 ' + device.level.toFixed(0) + '%';
  }

  static clone(device: DeviceState): DeviceState {
    let copy: DeviceState = {
      id: device.id,
      name: device.name,
      type: device.type,
      room: device.room,
      power: device.power,
      level: device.level,
      targetTemp: device.targetTemp,
      online: device.online
    };
    return copy;
  }

  static cloneAll(devices: DeviceState[]): DeviceState[] {
    let list: DeviceState[] = [];
    for (let i = 0; i < devices.length; i++) {
      list.push(DeviceRules.clone(devices[i]));
    }
    return list;
  }
}

/** 宿舍初始设备清单：5 类 6 台设备 */
export const DEFAULT_DEVICES: DeviceState[] = [
  {
    id: 'light-main', name: '主照明', type: DeviceType.LIGHT, room: '起居区',
    power: false, level: 70, targetTemp: 26, online: true
  },
  {
    id: 'light-desk', name: '学习台灯', type: DeviceType.LIGHT, room: '学习区',
    power: false, level: 60, targetTemp: 26, online: true
  },
  {
    id: 'ac-01', name: '空调', type: DeviceType.AC, room: '起居区',
    power: false, level: 0, targetTemp: 26, online: true
  },
  {
    id: 'curtain-01', name: '电动窗帘', type: DeviceType.CURTAIN, room: '阳台',
    power: false, level: 0, targetTemp: 26, online: true
  },
  {
    id: 'socket-01', name: '智能插座', type: DeviceType.SOCKET, room: '玄关',
    power: false, level: 0, targetTemp: 26, online: true
  },
  {
    id: 'fan-01', name: '循环扇', type: DeviceType.FAN, room: '起居区',
    power: false, level: 25, targetTemp: 26, online: true
  }
];
