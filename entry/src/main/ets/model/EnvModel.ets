/**
 * 模拟环境数据模型。
 * 温度、湿度、光照强度与"是否有人"四项数据由用户在概览页拖动滑块或切换开关产生，
 * 规则引擎只读取该快照，不直接访问界面状态，因此可以在单元测试中构造任意输入。
 */
import { ErrorCode } from '../common/constants/Constants';

export interface EnvSnapshot {
  /** 温度 ℃ */
  temperature: number;
  /** 相对湿度 % */
  humidity: number;
  /** 光照强度 lx */
  lux: number;
  /** 是否有人 */
  occupied: boolean;
  /** 采样时间戳，0 表示未落盘 */
  updatedAt: number;
}

export class EnvRules {
  static readonly TEMP_MIN: number = 5;
  static readonly TEMP_MAX: number = 40;
  static readonly HUMIDITY_MIN: number = 0;
  static readonly HUMIDITY_MAX: number = 100;
  static readonly LUX_MIN: number = 0;
  static readonly LUX_MAX: number = 2000;

  static defaultEnv(): EnvSnapshot {
    let env: EnvSnapshot = {
      temperature: 26.5, humidity: 58, lux: 320, occupied: true, updatedAt: 0
    };
    return env;
  }

  static clone(env: EnvSnapshot): EnvSnapshot {
    let copy: EnvSnapshot = {
      temperature: env.temperature, humidity: env.humidity, lux: env.lux,
      occupied: env.occupied, updatedAt: env.updatedAt
    };
    return copy;
  }

  /** 越界值裁剪，保证引擎内部计算不会因为界面误操作产生非法状态 */
  static clamp(env: EnvSnapshot): EnvSnapshot {
    let copy: EnvSnapshot = {
      temperature: DeviceClamp.apply(env.temperature, EnvRules.TEMP_MIN, EnvRules.TEMP_MAX),
      humidity: DeviceClamp.apply(env.humidity, EnvRules.HUMIDITY_MIN, EnvRules.HUMIDITY_MAX),
      lux: DeviceClamp.apply(env.lux, EnvRules.LUX_MIN, EnvRules.LUX_MAX),
      occupied: env.occupied,
      updatedAt: env.updatedAt
    };
    return copy;
  }

  /**
   * 校验环境快照，返回错误码；空字符串表示通过。
   * 非有限数（NaN / Infinity）单独拦截，避免比较运算静默返回 false 造成"规则不触发"的假象。
   */
  static validate(env: EnvSnapshot): string {
    if (!Number.isFinite(env.temperature) || !Number.isFinite(env.humidity) || !Number.isFinite(env.lux)) {
      return ErrorCode.ENV_NOT_FINITE;
    }
    if (env.temperature < EnvRules.TEMP_MIN || env.temperature > EnvRules.TEMP_MAX) {
      return ErrorCode.ENV_TEMP_RANGE;
    }
    if (env.humidity < EnvRules.HUMIDITY_MIN || env.humidity > EnvRules.HUMIDITY_MAX) {
      return ErrorCode.ENV_HUMIDITY_RANGE;
    }
    if (env.lux < EnvRules.LUX_MIN || env.lux > EnvRules.LUX_MAX) {
      return ErrorCode.ENV_LUX_RANGE;
    }
    return ErrorCode.OK;
  }

  /** 错误码翻译成可以直接提示给用户的文案 */
  static errorText(code: string): string {
    if (code === ErrorCode.ENV_TEMP_RANGE) {
      return '温度超出 5—40℃ 的模拟范围';
    }
    if (code === ErrorCode.ENV_HUMIDITY_RANGE) {
      return '湿度超出 0—100% 的模拟范围';
    }
    if (code === ErrorCode.ENV_LUX_RANGE) {
      return '光照超出 0—2000lx 的模拟范围';
    }
    if (code === ErrorCode.ENV_NOT_FINITE) {
      return '环境数据不是有效数字，请重新设置';
    }
    return '';
  }

  static isSame(a: EnvSnapshot, b: EnvSnapshot): boolean {
    return a.temperature === b.temperature && a.humidity === b.humidity &&
      a.lux === b.lux && a.occupied === b.occupied;
  }

  static describe(env: EnvSnapshot): string {
    let occupied: string = env.occupied ? '有人' : '无人';
    return env.temperature.toFixed(1) + '℃ · 湿度' + env.humidity.toFixed(0) + '% · ' +
      env.lux.toFixed(0) + 'lx · ' + occupied;
  }
}

/** 内部小工具：裁剪，避免重复 import 设备模型造成循环依赖 */
class DeviceClamp {
  static apply(value: number, min: number, max: number): number {
    if (!Number.isFinite(value)) {
      return min;
    }
    if (value < min) {
      return min;
    }
    if (value > max) {
      return max;
    }
    return value;
  }
}
