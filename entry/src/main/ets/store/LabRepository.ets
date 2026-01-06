/**
 * 仓库层：统一负责"内存状态 ←→ 本地存储"的转换。
 * - 规则/设备/环境/场景 → Preferences（JSON 文本）
 * - 执行日志 → RDB
 * 读取时对每一段数据做完整性与类型校验，任何一段损坏都会回退到默认值并置位 recovered，
 * 由界面提示用户，避免坏数据导致启动崩溃。
 */
import { ErrorCode, LabConstants } from '../common/constants/Constants';
import { DEFAULT_DEVICES, DeviceRules, DeviceState, DeviceType } from '../model/DeviceModel';
import { EnvRules, EnvSnapshot } from '../model/EnvModel';
import { DEFAULT_RULES, Rule, RuleRules } from '../model/RuleModel';
import { BUILTIN_SCENARIOS, EnvScenario, ScenarioRules } from '../model/ScenarioModel';
import { RunBatch } from '../model/ExecutionModel';
import { LabStorage } from './KeyValueStore';
import { LogStore } from './LogStore';

export interface LabSnapshot {
  rules: Rule[];
  devices: DeviceState[];
  env: EnvSnapshot;
  scenarios: EnvScenario[];
  /** 是否因为数据损坏而回退过默认值 */
  recovered: boolean;
}

export class LabRepository {
  private storage: LabStorage;
  private logStore: LogStore;

  constructor(storage: LabStorage, logStore: LogStore) {
    this.storage = storage;
    this.logStore = logStore;
  }

  /** 同步读取全部业务状态，供页面 aboutToAppear 阶段调用 */
  load(): LabSnapshot {
    let recovered: boolean = false;

    let rulesText: string | null = this.storage.read(LabConstants.KEY_RULES);
    let rules: Rule[] | null = this.decodeRules(rulesText);
    if (rules === null) {
      rules = RuleRules.cloneAll(DEFAULT_RULES);
      // 键存在却解析失败，说明是损坏数据而不是首次启动
      if (rulesText !== null) {
        recovered = true;
      }
    }

    let devicesText: string | null = this.storage.read(LabConstants.KEY_DEVICES);
    let devices: DeviceState[] | null = this.decodeDevices(devicesText);
    if (devices === null) {
      devices = DeviceRules.cloneAll(DEFAULT_DEVICES);
      if (devicesText !== null) {
        recovered = true;
      }
    }

    let env: EnvSnapshot | null = this.decodeEnv(this.storage.read(LabConstants.KEY_ENV));
    if (env === null) {
      env = EnvRules.defaultEnv();
    } else if (EnvRules.validate(env) !== ErrorCode.OK) {
      env = EnvRules.defaultEnv();
      recovered = true;
    }

    let scenariosText: string | null = this.storage.read(LabConstants.KEY_SCENARIOS);
    let scenarios: EnvScenario[] | null = this.decodeScenarios(scenariosText);
    if (scenarios === null) {
      scenarios = ScenarioRules.cloneAll(BUILTIN_SCENARIOS);
      if (scenariosText !== null) {
        recovered = true;
      }
    }

    let schema: string | null = this.storage.read(LabConstants.KEY_SCHEMA);
    if (schema === null) {
      // 首次启动：把默认数据整体落盘，schema 版本用于后续迁移
      this.storage.write(LabConstants.KEY_SCHEMA, LabConstants.SCHEMA_VERSION.toString());
      this.storage.write(LabConstants.KEY_RULES, JSON.stringify(rules));
      this.storage.write(LabConstants.KEY_DEVICES, JSON.stringify(devices));
      this.storage.write(LabConstants.KEY_ENV, JSON.stringify(env));
      this.storage.write(LabConstants.KEY_SCENARIOS, JSON.stringify(scenarios));
    }

    let snapshot: LabSnapshot = {
      rules: rules, devices: devices, env: env, scenarios: scenarios, recovered: recovered
    };
    return snapshot;
  }

  async saveRules(rules: Rule[]): Promise<void> {
    await this.persist(LabConstants.KEY_RULES, JSON.stringify(rules));
  }

  async saveDevices(devices: DeviceState[]): Promise<void> {
    await this.persist(LabConstants.KEY_DEVICES, JSON.stringify(devices));
  }

  async saveEnv(env: EnvSnapshot): Promise<void> {
    await this.persist(LabConstants.KEY_ENV, JSON.stringify(env));
  }

  async saveScenarios(scenarios: EnvScenario[]): Promise<void> {
    await this.persist(LabConstants.KEY_SCENARIOS, JSON.stringify(scenarios));
  }

  /** 一次性写回全部数据，用于"恢复默认" */
  async saveAll(snapshot: LabSnapshot): Promise<void> {
    this.storage.write(LabConstants.KEY_SCHEMA, LabConstants.SCHEMA_VERSION.toString());
    this.storage.write(LabConstants.KEY_RULES, JSON.stringify(snapshot.rules));
    this.storage.write(LabConstants.KEY_DEVICES, JSON.stringify(snapshot.devices));
    this.storage.write(LabConstants.KEY_ENV, JSON.stringify(snapshot.env));
    this.storage.write(LabConstants.KEY_SCENARIOS, JSON.stringify(snapshot.scenarios));
    await this.storage.flush();
  }

  async appendLog(batch: RunBatch): Promise<void> {
    await this.logStore.append(batch);
  }

  async loadLogs(limit: number): Promise<RunBatch[]> {
    return await this.logStore.queryRecent(limit);
  }

  async clearLogs(): Promise<void> {
    await this.logStore.clear();
  }

  private async persist(key: string, text: string): Promise<void> {
    this.storage.write(key, text);
    await this.storage.flush();
  }

  private decodeRules(text: string | null): Rule[] | null {
    if (text === null) {
      return null;
    }
    try {
      let raw: Rule[] = JSON.parse(text) as Rule[];
      if (!Array.isArray(raw)) {
        return null;
      }
      let list: Rule[] = [];
      for (let i = 0; i < raw.length; i++) {
        let item: Rule = raw[i];
        if (item === undefined || item === null) {
          continue;
        }
        if (typeof item.id !== 'string' || typeof item.name !== 'string') {
          continue;
        }
        if (!Array.isArray(item.conditions) || !Array.isArray(item.actions)) {
          continue;
        }
        if (item.conditions.length === 0 || item.actions.length === 0) {
          continue;
        }
        list.push(RuleRules.clone(item));
      }
      return list.length === 0 ? null : list;
    } catch (err) {
      return null;
    }
  }

  private decodeDevices(text: string | null): DeviceState[] | null {
    if (text === null) {
      return null;
    }
    try {
      let raw: DeviceState[] = JSON.parse(text) as DeviceState[];
      if (!Array.isArray(raw)) {
        return null;
      }
      let list: DeviceState[] = [];
      for (let i = 0; i < raw.length; i++) {
        let item: DeviceState = raw[i];
        if (item === undefined || item === null) {
          continue;
        }
        if (typeof item.id !== 'string' || typeof item.name !== 'string') {
          continue;
        }
        if (!DeviceRepositorySupport.isKnownType(item.type)) {
          continue;
        }
        if (typeof item.power !== 'boolean' || typeof item.online !== 'boolean') {
          continue;
        }
        if (typeof item.level !== 'number' || typeof item.targetTemp !== 'number') {
          continue;
        }
        list.push(DeviceRules.clone(item));
      }
      return list.length === 0 ? null : list;
    } catch (err) {
      return null;
    }
  }

  private decodeEnv(text: string | null): EnvSnapshot | null {
    if (text === null) {
      return null;
    }
    try {
      let raw: EnvSnapshot = JSON.parse(text) as EnvSnapshot;
      if (typeof raw.temperature !== 'number' || typeof raw.humidity !== 'number' ||
        typeof raw.lux !== 'number' || typeof raw.occupied !== 'boolean') {
        return null;
      }
      return EnvRules.clone(raw);
    } catch (err) {
      return null;
    }
  }

  private decodeScenarios(text: string | null): EnvScenario[] | null {
    if (text === null) {
      return null;
    }
    try {
      let raw: EnvScenario[] = JSON.parse(text) as EnvScenario[];
      if (!Array.isArray(raw)) {
        return null;
      }
      let list: EnvScenario[] = [];
      for (let i = 0; i < raw.length; i++) {
        let item: EnvScenario = raw[i];
        if (item === undefined || item === null) {
          continue;
        }
        if (typeof item.id !== 'string' || typeof item.name !== 'string') {
          continue;
        }
        if (this.decodeEnvText(JSON.stringify(item.env)) === null) {
          continue;
        }
        list.push(ScenarioRules.clone(item));
      }
      // 内置场景必须存在，即使本地数据缺失也补齐，保证演练入口始终可用
      let merged: EnvScenario[] = ScenarioRules.cloneAll(BUILTIN_SCENARIOS);
      for (let i = 0; i < list.length; i++) {
        let custom: EnvScenario = list[i];
        if (custom.builtin) {
          continue;
        }
        merged.push(custom);
      }
      return merged;
    } catch (err) {
      return null;
    }
  }

  private decodeEnvText(text: string): EnvSnapshot | null {
    try {
      let raw: EnvSnapshot = JSON.parse(text) as EnvSnapshot;
      if (typeof raw.temperature !== 'number' || typeof raw.humidity !== 'number' ||
        typeof raw.lux !== 'number' || typeof raw.occupied !== 'boolean') {
        return null;
      }
      return EnvRules.clone(raw);
    } catch (err) {
      return null;
    }
  }
}

/** 设备类型白名单校验，防止损坏数据绕过枚举 */
class DeviceRepositorySupport {
  static isKnownType(type: DeviceType): boolean {
    return type === DeviceType.LIGHT || type === DeviceType.AC || type === DeviceType.CURTAIN ||
      type === DeviceType.SOCKET || type === DeviceType.FAN;
  }
}
