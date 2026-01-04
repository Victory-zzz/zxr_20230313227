/**
 * 全局常量定义。
 * 集中存放持久化键名、业务上限与界面文案，避免魔法值散落在各模块中。
 */
export class LabConstants {
  /** Preferences 实例名 */
  static readonly STORE_NAME: string = 'linklab_store';
  /** 关系型数据库文件名（执行日志） */
  static readonly DB_NAME: string = 'linklab_log.db';
  /** 数据库版本 */
  static readonly DB_VERSION: number = 1;

  /** 持久化键：数据结构版本 */
  static readonly KEY_SCHEMA: string = 'schema_version';
  static readonly KEY_RULES: string = 'rules_v1';
  static readonly KEY_DEVICES: string = 'devices_v1';
  static readonly KEY_ENV: string = 'env_v1';
  static readonly KEY_SCENARIOS: string = 'scenarios_v1';

  /** 当前数据结构版本，升级时用于迁移判断 */
  static readonly SCHEMA_VERSION: number = 1;

  /** 规则数量上限，防止列表与引擎耗时失控 */
  static readonly MAX_RULES: number = 20;
  /** 单条规则条件数量上限 */
  static readonly MAX_CONDITIONS: number = 3;
  /** 单条规则动作数量上限 */
  static readonly MAX_ACTIONS: number = 3;
  /** 日志保留批次上限 */
  static readonly MAX_LOG_BATCH: number = 50;
  /** 默认优先级 */
  static readonly DEFAULT_PRIORITY: number = 5;
  static readonly MIN_PRIORITY: number = 1;
  static readonly MAX_PRIORITY: number = 10;

  /** 页面文案 */
  static readonly APP_TITLE: string = '联动实验室';
  static readonly APP_SUBTITLE: string = 'DormLink Lab · 智能宿舍自动化规则编排';
  static readonly EMPTY_RULES: string = '还没有规则，点击右下角 + 新建一条';
  static readonly EMPTY_LOGS: string = '暂无执行记录，去「演练」运行一次场景吧';
  static readonly SAVED: string = '已保存';
  static readonly SAVE_FAILED: string = '保存失败，请重试';
  static readonly RUN_FAILED: string = '演练失败：';
  static readonly CONFLICT_TIP: string = '与其他规则存在冲突，已按优先级执行';
}

/** 业务错误码，统一由核心层返回，界面层负责翻译成提示语 */
export class ErrorCode {
  static readonly OK: string = '';
  static readonly ENV_TEMP_RANGE: string = 'ENV_TEMP_RANGE';
  static readonly ENV_HUMIDITY_RANGE: string = 'ENV_HUMIDITY_RANGE';
  static readonly ENV_LUX_RANGE: string = 'ENV_LUX_RANGE';
  static readonly ENV_NOT_FINITE: string = 'ENV_NOT_FINITE';
  static readonly RULE_NAME_EMPTY: string = 'RULE_NAME_EMPTY';
  static readonly RULE_COND_EMPTY: string = 'RULE_COND_EMPTY';
  static readonly RULE_COND_TOO_MANY: string = 'RULE_COND_TOO_MANY';
  static readonly RULE_ACTION_EMPTY: string = 'RULE_ACTION_EMPTY';
  static readonly RULE_PRIORITY_RANGE: string = 'RULE_PRIORITY_RANGE';
  static readonly RULE_LIMIT: string = 'RULE_LIMIT';
  static readonly STORE_READ_FAILED: string = 'STORE_READ_FAILED';
  static readonly STORE_PARSE_FAILED: string = 'STORE_PARSE_FAILED';
}
