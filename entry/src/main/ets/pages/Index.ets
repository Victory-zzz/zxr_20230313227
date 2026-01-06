/**
 * 联动实验室主页面。
 * 结构：顶部状态栏 + 四个 Tab（概览 / 规则 / 演练 / 日志）+ 规则编辑半模态。
 * 状态管理：页面持有 rules / devices / env / scenarios / logs 等 @State，
 * 所有修改都通过"复制 → 修改 → 整体赋值"的方式触发刷新，并调用 LabService 落盘。
 */
import { common } from '@kit.AbilityKit';
import { LabService } from '../service/LabService';
import { CommonUtils } from '../common/utils/CommonUtils';
import { LabConstants } from '../common/constants/Constants';
import { DeviceRules, DeviceState, DeviceType } from '../model/DeviceModel';
import { EnvRules, EnvSnapshot } from '../model/EnvModel';
import {
  ActionType, CompareOp, LogicOp, Metric, Rule, RuleAction, RuleCondition, RuleRules
} from '../model/RuleModel';
import { EnvScenario, ScenarioRules } from '../model/ScenarioModel';
import {
  ConflictPair, DeviceChange, ExecutionRules, ExecutionStep, RunBatch, RunResult
} from '../model/ExecutionModel';
import { RuleEngine } from '../core/RuleEngine';

const COLOR_BG: string = '#F2F4F8';
const COLOR_CARD: string = '#FFFFFF';
const COLOR_TEXT: string = '#111827';
const COLOR_SUB: string = '#6B7280';
const COLOR_PRIMARY: string = '#1F6FEB';
const COLOR_GREEN: string = '#0E9F6E';
const COLOR_ORANGE: string = '#C2410C';
const COLOR_RED: string = '#B91C1C';
const COLOR_LINE: string = '#E5E7EB';

@Entry
@Component
struct Index {
  @State ready: boolean = false;
  @State activeTab: number = 0;
  @State rules: Rule[] = [];
  @State devices: DeviceState[] = [];
  @State env: EnvSnapshot = EnvRules.defaultEnv();
  @State scenarios: EnvScenario[] = [];
  @State logs: RunBatch[] = [];
  @State lastResult: RunResult | null = null;
  @State lastScenarioName: string = '';
  @State showEditor: boolean = false;
  @State draft: Rule = RuleRules.createEmpty(0);
  @State draftIsNew: boolean = true;
  @State expandedBatch: string = '';
  @State busy: boolean = false;
  @State conflictPairs: ConflictPair[] = [];
  @State previewTriggered: number = 0;

  private service: LabService | null = null;
  private saveTimer: number = -1;

  aboutToAppear(): void {
    this.bootstrap();
  }

  aboutToDisappear(): void {
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
    }
  }

  private async bootstrap(): Promise<void> {
    try {
      let context: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.service = await LabService.create(context);
      let snapshot = this.service.snapshot();
      this.rules = snapshot.rules;
      this.devices = snapshot.devices;
      this.env = snapshot.env;
      this.scenarios = snapshot.scenarios;
      this.logs = await this.service.loadLogs(LabConstants.MAX_LOG_BATCH);
      this.ready = true;
      this.refreshPreview();
      if (snapshot.recovered) {
        CommonUtils.toast('检测到本地数据损坏，已恢复默认配置');
      }
    } catch (err) {
      CommonUtils.toast('初始化失败，请重启应用');
    }
  }

  // ---------------- 持久化封装 ----------------

  private async persistRules(next: Rule[]): Promise<void> {
    this.rules = next;
    this.refreshPreview();
    if (this.service === null) {
      return;
    }
    try {
      await this.service.saveRules(next);
    } catch (err) {
      CommonUtils.toast(LabConstants.SAVE_FAILED);
    }
  }

  private async persistDevices(next: DeviceState[]): Promise<void> {
    this.devices = next;
    this.refreshPreview();
    if (this.service === null) {
      return;
    }
    try {
      await this.service.saveDevices(next);
    } catch (err) {
      CommonUtils.toast(LabConstants.SAVE_FAILED);
    }
  }

  private scheduleEnvSave(): void {
    this.refreshPreview();
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout(() => {
      this.saveTimer = -1;
      this.flushEnv();
    }, 400);
  }

  private async flushEnv(): Promise<void> {
    if (this.service === null) {
      return;
    }
    try {
      await this.service.saveEnv(this.env);
    } catch (err) {
      CommonUtils.toast(LabConstants.SAVE_FAILED);
    }
  }

  private async persistScenarios(next: EnvScenario[]): Promise<void> {
    this.scenarios = next;
    if (this.service === null) {
      return;
    }
    try {
      await this.service.saveScenarios(next);
    } catch (err) {
      CommonUtils.toast(LabConstants.SAVE_FAILED);
    }
  }

  // ---------------- 业务操作 ----------------

  private refreshPreview(): void {
    let result: RunResult = RuleEngine.run(this.env, this.devices, this.rules, {
      now: Date.now(), scenarioId: 'preview', scenarioName: '当前环境'
    });
    if (result.ok) {
      this.conflictPairs = result.batch.conflicts;
      this.previewTriggered = result.batch.triggeredRules;
    } else {
      this.conflictPairs = [];
      this.previewTriggered = 0;
    }
  }

  private setEnvTemperature(value: number): void {
    let next: EnvSnapshot = EnvRules.clone(this.env);
    next.temperature = Math.round(value * 2) / 2;
    next.updatedAt = Date.now();
    this.env = next;
    this.scheduleEnvSave();
  }

  private setEnvHumidity(value: number): void {
    let next: EnvSnapshot = EnvRules.clone(this.env);
    next.humidity = Math.round(value);
    next.updatedAt = Date.now();
    this.env = next;
    this.scheduleEnvSave();
  }

  private setEnvLux(value: number): void {
    let next: EnvSnapshot = EnvRules.clone(this.env);
    next.lux = Math.round(value);
    next.updatedAt = Date.now();
    this.env = next;
    this.scheduleEnvSave();
  }

  private setEnvOccupied(value: boolean): void {
    let next: EnvSnapshot = EnvRules.clone(this.env);
    next.occupied = value;
    next.updatedAt = Date.now();
    this.env = next;
    this.scheduleEnvSave();
  }

  private setPower(deviceId: string, power: boolean): void {
    let next: DeviceState[] = DeviceRules.cloneAll(this.devices);
    for (let i = 0; i < next.length; i++) {
      if (next[i].id === deviceId) {
        next[i].power = power;
      }
    }
    this.persistDevices(next);
  }

  private setLevel(deviceId: string, level: number): void {
    let next: DeviceState[] = DeviceRules.cloneAll(this.devices);
    for (let i = 0; i < next.length; i++) {
      if (next[i].id === deviceId) {
        next[i].level = DeviceRules.clampLevel(level);
      }
    }
    this.persistDevices(next);
  }

  private setTargetTemp(deviceId: string, temp: number): void {
    let next: DeviceState[] = DeviceRules.cloneAll(this.devices);
    for (let i = 0; i < next.length; i++) {
      if (next[i].id === deviceId) {
        next[i].targetTemp = DeviceRules.clampTemp(temp);
      }
    }
    this.persistDevices(next);
  }

  private openNewRule(): void {
    if (this.rules.length >= LabConstants.MAX_RULES) {
      CommonUtils.toast(RuleRules.errorText('RULE_LIMIT'));
      return;
    }
    let now: number = Date.now();
    let rule: Rule = RuleRules.createEmpty(now);
    rule.id = this.service !== null ? this.service.nextRuleId(this.rules) : 'R-' + now;
    this.draft = rule;
    this.draftIsNew = true;
    this.showEditor = true;
  }

  private openEditRule(rule: Rule): void {
    this.draft = RuleRules.clone(rule);
    this.draftIsNew = false;
    this.showEditor = true;
  }

  private async saveDraft(): Promise<void> {
    let draft: Rule = RuleRules.clone(this.draft);
    let code: string = RuleRules.validate(draft);
    if (code !== '') {
      CommonUtils.toast(RuleRules.errorText(code));
      return;
    }
    draft.updatedAt = Date.now();
    let next: Rule[] = [];
    let replaced: boolean = false;
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id === draft.id) {
        next.push(draft);
        replaced = true;
      } else {
        next.push(RuleRules.clone(this.rules[i]));
      }
    }
    if (!replaced) {
      next.push(draft);
    }
    this.showEditor = false;
    await this.persistRules(next);
    CommonUtils.toast(LabConstants.SAVED);
  }

  private async toggleRule(ruleId: string, enabled: boolean): Promise<void> {
    let next: Rule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      let item: Rule = RuleRules.clone(this.rules[i]);
      if (item.id === ruleId) {
        item.enabled = enabled;
        item.updatedAt = Date.now();
      }
      next.push(item);
    }
    await this.persistRules(next);
  }

  private confirmDeleteRule(rule: Rule): void {
    let uiContext = this.getUIContext();
    uiContext.showAlertDialog({
      title: '删除规则',
      message: '确定删除「' + rule.name + '」吗？删除后不可恢复。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_RED,
        action: () => {
          this.deleteRule(rule.id);
        }
      }
    });
  }

  private async deleteRule(ruleId: string): Promise<void> {
    let next: Rule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id !== ruleId) {
        next.push(RuleRules.clone(this.rules[i]));
      }
    }
    await this.persistRules(next);
    CommonUtils.toast('规则已删除');
  }

  private async runScenario(scenarioId: string, scenarioName: string, env: EnvSnapshot): Promise<void> {
    if (this.service === null || this.busy) {
      return;
    }
    this.busy = true;
    let targetEnv: EnvSnapshot = EnvRules.clone(env);
    this.env = targetEnv;
    try {
      await this.service.saveEnv(targetEnv);
      let result: RunResult = await this.service.run(targetEnv, scenarioId, scenarioName);
      this.lastResult = result;
      this.lastScenarioName = scenarioName;
      if (result.ok) {
        this.devices = result.deviceStates;
        this.logs = await this.service.loadLogs(LabConstants.MAX_LOG_BATCH);
        this.refreshPreview();
        CommonUtils.toast('演练完成：' + ExecutionRules.batchSummary(result.batch));
      } else {
        CommonUtils.toast(result.errorMessage);
      }
    } catch (err) {
      CommonUtils.toast(LabConstants.RUN_FAILED + JSON.stringify(err));
    }
    this.busy = false;
    this.activeTab = 2;
  }

  private async saveCurrentAsScenario(): Promise<void> {
    let now: number = Date.now();
    let scenario: EnvScenario = {
      id: 'S-' + now,
      name: '自定义场景 ' + (this.scenarios.length + 1),
      note: '由当前环境保存',
      env: EnvRules.clone(this.env),
      builtin: false
    };
    let next: EnvScenario[] = ScenarioRules.cloneAll(this.scenarios);
    next.push(scenario);
    await this.persistScenarios(next);
    CommonUtils.toast('场景已保存到本地');
  }

  private async clearLogs(): Promise<void> {
    let uiContext = this.getUIContext();
    uiContext.showAlertDialog({
      title: '清空执行记录',
      message: '将删除全部演练日志，确定继续吗？',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: COLOR_RED,
        action: () => {
          this.doClearLogs();
        }
      }
    });
  }

  private async doClearLogs(): Promise<void> {
    if (this.service === null) {
      return;
    }
    try {
      await this.service.clearLogs();
      this.logs = [];
      this.expandedBatch = '';
      CommonUtils.toast('执行记录已清空');
    } catch (err) {
      CommonUtils.toast('清空失败，请重试');
    }
  }

  private ruleById(ruleId: string): Rule | null {
    for (let i = 0; i < this.rules.length; i++) {
      if (this.rules[i].id === ruleId) {
        return this.rules[i];
      }
    }
    return null;
  }

  private deviceName(deviceId: string): string {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === deviceId) {
        return this.devices[i].name;
      }
    }
    return deviceId;
  }

  private deviceType(deviceId: string): DeviceType {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === deviceId) {
        return this.devices[i].type;
      }
    }
    return DeviceType.LIGHT;
  }

  private namesMap(): Map<string, string> {
    let map: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < this.devices.length; i++) {
      map.set(this.devices[i].id, this.devices[i].name);
    }
    return map;
  }

  private typesMap(): Map<string, DeviceType> {
    let map: Map<string, DeviceType> = new Map<string, DeviceType>();
    for (let i = 0; i < this.devices.length; i++) {
      map.set(this.devices[i].id, this.devices[i].type);
    }
    return map;
  }

  private onlineCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].online) {
        count++;
      }
    }
    return count;
  }

  private activeCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].power) {
        count++;
      }
    }
    return count;
  }

  private metricOptions(): SelectOption[] {
    let options: SelectOption[] = [
      { value: '温度' }, { value: '湿度' }, { value: '光照' }, { value: '有人' }
    ];
    return options;
  }

  private opOptions(): SelectOption[] {
    let options: SelectOption[] = [
      { value: '≥' }, { value: '>' }, { value: '≤' }, { value: '<' }, { value: '=' }
    ];
    return options;
  }

  private metricAt(index: number): Metric {
    if (index === 1) {
      return Metric.HUMIDITY;
    }
    if (index === 2) {
      return Metric.LUX;
    }
    if (index === 3) {
      return Metric.OCCUPIED;
    }
    return Metric.TEMPERATURE;
  }

  private metricIndex(metric: Metric): number {
    if (metric === Metric.TEMPERATURE) {
      return 0;
    }
    if (metric === Metric.HUMIDITY) {
      return 1;
    }
    if (metric === Metric.LUX) {
      return 2;
    }
    return 3;
  }

  private opAt(index: number): CompareOp {
    if (index === 1) {
      return CompareOp.GT;
    }
    if (index === 2) {
      return CompareOp.LTE;
    }
    if (index === 3) {
      return CompareOp.LT;
    }
    if (index === 4) {
      return CompareOp.EQ;
    }
    return CompareOp.GTE;
  }

  private opIndex(op: CompareOp): number {
    if (op === CompareOp.GTE) {
      return 0;
    }
    if (op === CompareOp.GT) {
      return 1;
    }
    if (op === CompareOp.LTE) {
      return 2;
    }
    if (op === CompareOp.LT) {
      return 3;
    }
    return 4;
  }

  private deviceOptions(): SelectOption[] {
    let options: SelectOption[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      options.push({ value: this.devices[i].name });
    }
    return options;
  }

  private deviceIndex(deviceId: string): number {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === deviceId) {
        return i;
      }
    }
    return 0;
  }

  private actionOptions(type: DeviceType): SelectOption[] {
    let options: SelectOption[] = [{ value: '开机' }, { value: '关机' }];
    if (DeviceRules.supportsLevel(type)) {
      options.push({ value: '设置档位' });
    }
    if (DeviceRules.supportsTemp(type)) {
      options.push({ value: '设置温度' });
    }
    return options;
  }

  private actionIndex(action: RuleAction): number {
    if (action.type === ActionType.POWER_ON) {
      return 0;
    }
    if (action.type === ActionType.POWER_OFF) {
      return 1;
    }
    if (action.type === ActionType.SET_LEVEL) {
      return 2;
    }
    return 3;
  }

  private actionByIndex(index: number, type: DeviceType, current: RuleAction): ActionType {
    if (index === 0) {
      return ActionType.POWER_ON;
    }
    if (index === 1) {
      return ActionType.POWER_OFF;
    }
    if (index === 2) {
      return ActionType.SET_LEVEL;
    }
    return ActionType.SET_TEMP;
  }

  private actionNeedsValue(type: ActionType): boolean {
    return type === ActionType.SET_LEVEL || type === ActionType.SET_TEMP;
  }

  private touchDraft(): void {
    this.draft = RuleRules.clone(this.draft);
  }

  // ---------------- UI ----------------

  build() {
    Column() {
      this.HeaderBar()
      if (!this.ready) {
        Column() {
          LoadingProgress().width(48).height(48).color(COLOR_PRIMARY)
          Text('正在加载本地数据…').fontSize(12).fontColor(COLOR_SUB).margin({ top: 12 })
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        Tabs({ barPosition: BarPosition.End, index: this.activeTab }) {
          TabContent() {
            this.OverviewTab()
          }.tabBar(this.TabItem(0, '概览', '🏠'))

          TabContent() {
            this.RulesTab()
          }.tabBar(this.TabItem(1, '规则', '⚙'))

          TabContent() {
            this.SimulateTab()
          }.tabBar(this.TabItem(2, '演练', '▶'))

          TabContent() {
            this.LogsTab()
          }.tabBar(this.TabItem(3, '日志', '📋'))
        }
        .barMode(BarMode.Fixed)
        .barHeight(62)
        .onChange((index: number) => {
          this.activeTab = index;
        })
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_BG)
    .bindSheet($$this.showEditor, this.RuleEditorSheet(), {
      height: SheetSize.LARGE,
      dragBar: true,
      showClose: true,
      backgroundColor: COLOR_CARD
    })
  }

  @Builder
  HeaderBar() {
    Column() {
      Row() {
        Column() {
          Text(LabConstants.APP_TITLE)
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text(LabConstants.APP_SUBTITLE)
            .fontSize(11)
            .fontColor('#C7D8FF')
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Column() {
          Text(this.previewTriggered.toString())
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text('当前触发')
            .fontSize(10)
            .fontColor('#C7D8FF')
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')

      Row() {
        // 注意：统计文字直接在此处由 @State 计算并渲染。
        // 若作为参数传给 @Builder 子函数（按值传递），状态变化时子函数不会刷新，
        // 会出现"规则 0 条"之类的陈旧显示（详见报告 5.3 问题三）。
        Text('规则 ' + this.rules.length.toString() + ' 条')
          .fontSize(11)
          .fontColor('#E8F0FF')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor('#FFFFFF22')
          .borderRadius(20)
          .margin({ right: 8 })
        Text('设备 ' + this.activeCount().toString() + '/' + this.devices.length.toString() + ' 开启')
          .fontSize(11)
          .fontColor('#E8F0FF')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor('#FFFFFF22')
          .borderRadius(20)
          .margin({ right: 8 })
        Text('冲突 ' + this.conflictPairs.length.toString() + ' 处')
          .fontSize(11)
          .fontColor('#E8F0FF')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor('#FFFFFF22')
          .borderRadius(20)
      }
      .width('100%')
      .margin({ top: 14 })
    }
    .padding({ left: 20, right: 20, top: 18, bottom: 16 })
    .width('100%')
    .linearGradient({ angle: 135, colors: [['#1B3FA0', 0.0], ['#2F6BEA', 1.0]] })
  }

  @Builder
  HeaderChip(text: string) {
    Text(text)
      .fontSize(11)
      .fontColor('#E8F0FF')
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#FFFFFF22')
      .borderRadius(20)
      .margin({ right: 8 })
  }

  @Builder
  TabItem(index: number, title: string, icon: string) {
    Column() {
      Text(icon)
        .fontSize(18)
        .opacity(this.activeTab === index ? 1 : 0.5)
      Text(title)
        .fontSize(11)
        .fontColor(this.activeTab === index ? COLOR_PRIMARY : COLOR_SUB)
        .fontWeight(this.activeTab === index ? FontWeight.Medium : FontWeight.Normal)
        .margin({ top: 2 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  SectionTitle(title: string, subtitle: string) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT)
      Blank()
      Text(subtitle)
        .fontSize(11)
        .fontColor(COLOR_SUB)
    }
    .width('100%')
    .margin({ top: 6, bottom: 10 })
  }

  // ---------------- 概览 ----------------

  @Builder
  OverviewTab() {
    Scroll() {
      Column() {
        this.SectionTitle('模拟环境', '拖动即可改变规则输入')
        Column() {
          this.EnvSliderRow('温度', this.env.temperature.toFixed(1) + ' ℃',
            this.env.temperature, EnvRules.TEMP_MIN, EnvRules.TEMP_MAX, 0.5, 0)
          Divider().color(COLOR_LINE).margin({ top: 10, bottom: 10 })
          this.EnvSliderRow('湿度', this.env.humidity.toFixed(0) + ' %',
            this.env.humidity, EnvRules.HUMIDITY_MIN, EnvRules.HUMIDITY_MAX, 1, 1)
          Divider().color(COLOR_LINE).margin({ top: 10, bottom: 10 })
          this.EnvSliderRow('光照', this.env.lux.toFixed(0) + ' lx',
            this.env.lux, EnvRules.LUX_MIN, EnvRules.LUX_MAX, 10, 2)
          Divider().color(COLOR_LINE).margin({ top: 10, bottom: 10 })
          Row() {
            Column() {
              Text('是否有人').fontSize(13).fontColor(COLOR_TEXT)
              Text(this.env.occupied ? '当前：有人，归寝类规则生效' : '当前：无人，节能类规则生效')
                .fontSize(11).fontColor(COLOR_SUB).margin({ top: 2 })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.env.occupied })
              .selectedColor(COLOR_PRIMARY)
              .onChange((isOn: boolean) => {
                this.setEnvOccupied(isOn);
              })
          }.width('100%')
        }
        .padding(16)
        .backgroundColor(COLOR_CARD)
        .borderRadius(16)
        .width('100%')

        Row() {
          this.SectionTitle('宿舍设备', this.onlineCount().toString() + ' 台在线')
        }.width('100%').margin({ top: 16 })

        ForEach(this.devices, (device: DeviceState) => {
          this.DeviceCard(device)
        }, (device: DeviceState) => device.id)

        Text('提示：设备状态同样会被规则引擎修改，演练结束后可回到此页查看')
          .fontSize(11)
          .fontColor(COLOR_SUB)
          .margin({ top: 4, bottom: 24 })
          .width('100%')
      }
      .padding({ left: 16, right: 16, top: 12 })
      .width('100%')
    }
    .scrollBar(BarState.Off)
    .width('100%')
    .height('100%')
  }

  @Builder
  EnvSliderRow(label: string, valueText: string, value: number, min: number, max: number,
    step: number, kind: number) {
    Column() {
      Row() {
        Text(label).fontSize(13).fontColor(COLOR_TEXT)
        Blank()
        Text(valueText).fontSize(13).fontColor(COLOR_PRIMARY).fontWeight(FontWeight.Medium)
      }.width('100%')

      Slider({ value: value, min: min, max: max, step: step })
        .selectedColor(COLOR_PRIMARY)
        .trackThickness(4)
        .width('100%')
        .onChange((current: number) => {
          if (kind === 0) {
            this.setEnvTemperature(current);
          } else if (kind === 1) {
            this.setEnvHumidity(current);
          } else {
            this.setEnvLux(current);
          }
        })
    }.width('100%')
  }

  @Builder
  DeviceCard(device: DeviceState) {
    Column() {
      Row() {
        Text(DeviceRules.icon(device.type))
          .fontSize(22)
          .width(38)
          .height(38)
          .textAlign(TextAlign.Center)
          .backgroundColor('#EEF4FF')
          .borderRadius(10)

        Column() {
          Row() {
            Text(device.name).fontSize(15).fontWeight(FontWeight.Medium).fontColor(COLOR_TEXT)
            Text(DeviceRules.typeLabel(device.type))
              .fontSize(10)
              .fontColor(COLOR_SUB)
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .backgroundColor('#F3F4F6')
              .borderRadius(6)
              .margin({ left: 6 })
          }
          Text(DeviceRules.stateText(device))
            .fontSize(11)
            .fontColor(device.power ? COLOR_GREEN : COLOR_SUB)
            .margin({ top: 3 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 10 })

        Toggle({ type: ToggleType.Switch, isOn: device.power })
          .selectedColor(COLOR_PRIMARY)
          .onChange((isOn: boolean) => {
            this.setPower(device.id, isOn);
          })
      }
      .width('100%')

      if (device.power && DeviceRules.supportsLevel(device.type)) {
        Row() {
          Text(device.type === DeviceType.CURTAIN ? '开合' :
            (device.type === DeviceType.FAN ? '风速' : '亮度'))
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .width(36)
          Slider({ value: device.level, min: 0, max: 100, step: 5 })
            .selectedColor(COLOR_PRIMARY)
            .layoutWeight(1)
            .onChange((current: number) => {
              this.setLevel(device.id, current);
            })
          Text(device.level.toFixed(0) + '%')
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .width(40)
            .textAlign(TextAlign.End)
        }
        .width('100%')
        .margin({ top: 6 })
      }

      if (device.power && device.type === DeviceType.AC) {
        Row() {
          Text('目标温度').fontSize(11).fontColor(COLOR_SUB).width(56)
          Slider({ value: device.targetTemp, min: 16, max: 30, step: 1 })
            .selectedColor(COLOR_PRIMARY)
            .layoutWeight(1)
            .onChange((current: number) => {
              this.setTargetTemp(device.id, current);
            })
          Text(device.targetTemp.toFixed(0) + '℃')
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .width(40)
            .textAlign(TextAlign.End)
        }
        .width('100%')
        .margin({ top: 6 })
      }
    }
    .padding(14)
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
    .margin({ bottom: 10 })
  }

  // ---------------- 规则 ----------------

  @Builder
  RulesTab() {
    Column() {
      Scroll() {
        Column() {
          this.SectionTitle('自动化规则', this.rules.length.toString() + ' 条 · 点击卡片编辑')

          if (this.conflictPairs.length > 0) {
            Row() {
              Text('⚠').fontSize(14).fontColor(COLOR_ORANGE)
              Text('当前环境下 ' + this.conflictPairs.length.toString() +
                ' 处控制冲突，将按优先级执行，优先级相同时先创建的规则优先')
                .fontSize(11)
                .fontColor(COLOR_ORANGE)
                .layoutWeight(1)
                .margin({ left: 6 })
            }
            .padding(12)
            .width('100%')
            .backgroundColor('#FFF7ED')
            .borderRadius(12)
            .margin({ bottom: 12 })
          }

          if (this.rules.length === 0) {
            Text(LabConstants.EMPTY_RULES)
              .fontSize(12)
              .fontColor(COLOR_SUB)
              .padding(24)
              .width('100%')
              .textAlign(TextAlign.Center)
          }

          ForEach(this.rules, (rule: Rule) => {
            this.RuleCard(rule)
          }, (rule: Rule) => rule.id + '_' + rule.updatedAt.toString())

          Button('+ 新建规则')
            .width('100%')
            .height(46)
            .backgroundColor(COLOR_PRIMARY)
            .fontColor('#FFFFFF')
            .borderRadius(14)
            .margin({ top: 4, bottom: 24 })
            .onClick(() => {
              this.openNewRule();
            })
        }
        .padding({ left: 16, right: 16, top: 12 })
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  RuleCard(rule: Rule) {
    Column() {
      Row() {
        Text('P' + rule.priority.toString())
          .fontSize(11)
          .fontColor('#FFFFFF')
          .fontWeight(FontWeight.Medium)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(rule.priority >= 8 ? COLOR_RED : (rule.priority >= 5 ? COLOR_ORANGE : COLOR_SUB))
          .borderRadius(8)
        Text(rule.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(rule.enabled ? COLOR_TEXT : '#9CA3AF')
          .layoutWeight(1)
          .margin({ left: 8 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Toggle({ type: ToggleType.Switch, isOn: rule.enabled })
          .selectedColor(COLOR_GREEN)
          .onChange((isOn: boolean) => {
            this.toggleRule(rule.id, isOn);
          })
      }
      .width('100%')

      Text('当 ' + RuleRules.conditionSummary(rule))
        .fontSize(12)
        .fontColor(COLOR_SUB)
        .margin({ top: 8 })
        .width('100%')

      Text('执行 ' + RuleRules.actionSummary(rule, this.namesMap(), this.typesMap()))
        .fontSize(12)
        .fontColor(COLOR_PRIMARY)
        .margin({ top: 4 })
        .width('100%')

      Row() {
        Text('ID ' + rule.id + ' · ' + RuleRules.priorityText(rule.priority))
          .fontSize(10)
          .fontColor('#9CA3AF')
        Blank()
        Text('编辑')
          .fontSize(12)
          .fontColor(COLOR_PRIMARY)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .onClick(() => {
            this.openEditRule(rule);
          })
        Text('删除')
          .fontSize(12)
          .fontColor(COLOR_RED)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .onClick(() => {
            this.confirmDeleteRule(rule);
          })
      }
      .width('100%')
      .margin({ top: 8 })
    }
    .padding(14)
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
    .margin({ bottom: 10 })
    .opacity(rule.enabled ? 1 : 0.72)
    .onClick(() => {
      this.openEditRule(rule);
    })
  }

  // ---------------- 演练 ----------------

  @Builder
  SimulateTab() {
    Scroll() {
      Column() {
        this.SectionTitle('环境场景', '选择一组预设数据快速演练')

        ForEach(this.scenarios, (scenario: EnvScenario) => {
          this.ScenarioCard(scenario)
        }, (scenario: EnvScenario) => scenario.id)

        Row() {
          Button('保存当前环境为场景')
            .layoutWeight(1)
            .height(42)
            .fontSize(13)
            .fontColor(COLOR_PRIMARY)
            .backgroundColor('#EAF1FF')
            .borderRadius(12)
            .onClick(() => {
              this.saveCurrentAsScenario();
            })
          Button(this.busy ? '运行中…' : '运行当前环境')
            .layoutWeight(1)
            .height(42)
            .fontSize(13)
            .fontColor('#FFFFFF')
            .backgroundColor(COLOR_PRIMARY)
            .borderRadius(12)
            .margin({ left: 10 })
            .enabled(!this.busy)
            .onClick(() => {
              this.runScenario('S-CURRENT', '当前环境', this.env);
            })
        }
        .width('100%')
        .margin({ top: 6, bottom: 18 })

        if (this.lastResult !== null) {
          this.ResultCard(this.lastResult)
        }
      }
      .padding({ left: 16, right: 16, top: 12, bottom: 24 })
      .width('100%')
    }
    .scrollBar(BarState.Off)
    .width('100%')
    .height('100%')
  }

  @Builder
  ScenarioCard(scenario: EnvScenario) {
    Column() {
      Row() {
        Column() {
          Row() {
            Text(scenario.name).fontSize(15).fontWeight(FontWeight.Medium).fontColor(COLOR_TEXT)
            Text(scenario.builtin ? '内置' : '自定义')
              .fontSize(10)
              .fontColor(scenario.builtin ? COLOR_PRIMARY : COLOR_GREEN)
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .backgroundColor(scenario.builtin ? '#EAF1FF' : '#E7F7F0')
              .borderRadius(6)
              .margin({ left: 6 })
          }
          Text(ScenarioRules.summary(scenario))
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .margin({ top: 4 })
          Text(scenario.note)
            .fontSize(11)
            .fontColor('#9CA3AF')
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button('运行')
          .fontSize(12)
          .height(32)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_GREEN)
          .borderRadius(10)
          .enabled(!this.busy)
          .onClick(() => {
            this.runScenario(scenario.id, scenario.name, scenario.env);
          })
      }
      .width('100%')
    }
    .padding(14)
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
    .margin({ bottom: 10 })
  }

  @Builder
  ResultCard(result: RunResult) {
    Column() {
      Row() {
        Column() {
          Text('演练结果 · ' + this.lastScenarioName)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
          Text(ExecutionRules.batchSummary(result.batch))
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text(result.ok ? '完成' : '失败')
          .fontSize(11)
          .fontColor(result.ok ? COLOR_GREEN : COLOR_RED)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(result.ok ? '#E7F7F0' : '#FEE2E2')
          .borderRadius(8)
      }
      .width('100%')

      if (result.batch.conflicts.length > 0) {
        Column() {
          Text('冲突处理记录')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_ORANGE)
            .width('100%')
          ForEach(result.batch.conflicts, (pair: ConflictPair) => {
            Text('· ' + pair.deviceName + '的' + pair.fieldText + '：' + pair.winnerRuleId + '（' +
              pair.winnerValue + '）优先于 ' + pair.loserRuleId + '（' + pair.loserValue + '）')
              .fontSize(11)
              .fontColor(COLOR_ORANGE)
              .width('100%')
              .margin({ top: 4 })
          }, (pair: ConflictPair, index: number) => index.toString())
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#FFF7ED')
        .borderRadius(12)
        .margin({ top: 10 })
      }

      Text('执行顺序')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT)
        .width('100%')
        .margin({ top: 12, bottom: 4 })

      ForEach(result.batch.steps, (step: ExecutionStep) => {
        this.StepRow(step)
      }, (step: ExecutionStep, index: number) => index.toString())
    }
    .padding(16)
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
  }

  @Builder
  StepRow(step: ExecutionStep) {
    Column() {
      Row() {
        Text(step.seq > 0 ? step.seq.toString() : '–')
          .fontSize(11)
          .fontColor('#FFFFFF')
          .width(20)
          .height(20)
          .textAlign(TextAlign.Center)
          .backgroundColor(step.seq > 0 ? COLOR_PRIMARY : '#9CA3AF')
          .borderRadius(10)
        Text(step.ruleName)
          .fontSize(13)
          .fontColor(COLOR_TEXT)
          .margin({ left: 8 })
          .layoutWeight(1)
        Text(ExecutionRules.statusLabel(step.status))
          .fontSize(11)
          .fontColor(ExecutionRules.statusColor(step.status))
      }
      .width('100%')

      Text(step.conditionText)
        .fontSize(11)
        .fontColor(COLOR_SUB)
        .margin({ left: 28, top: 4 })

      ForEach(step.changes, (change: DeviceChange) => {
        Text('· ' + ExecutionRules.changeText(change))
          .fontSize(11)
          .fontColor(COLOR_GREEN)
          .margin({ left: 28, top: 2 })
      }, (change: DeviceChange, index: number) => index.toString())

      if (step.note.length > 0) {
        Text(step.note)
          .fontSize(11)
          .fontColor(COLOR_ORANGE)
          .margin({ left: 28, top: 2 })
      }
    }
    .width('100%')
    .padding({ top: 7, bottom: 7 })
    .border({ width: { bottom: 1 }, color: COLOR_LINE })
  }

  // ---------------- 日志 ----------------

  @Builder
  LogsTab() {
    Column() {
      Scroll() {
        Column() {
          Row() {
            Text('执行记录')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_TEXT)
            Blank()
            Text('清空')
              .fontSize(12)
              .fontColor(COLOR_RED)
              .onClick(() => {
                this.clearLogs();
              })
          }
          .width('100%')
          .margin({ top: 6, bottom: 10 })

          if (this.logs.length === 0) {
            Text(LabConstants.EMPTY_LOGS)
              .fontSize(12)
              .fontColor(COLOR_SUB)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 60 })
          }

          ForEach(this.logs, (batch: RunBatch) => {
            this.LogCard(batch)
          }, (batch: RunBatch) => batch.id)
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 24 })
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  LogCard(batch: RunBatch) {
    Column() {
      Row() {
        Column() {
          Text(batch.scenarioName)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT)
          Text(CommonUtils.formatFullTime(batch.startedAt))
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .margin({ top: 3 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Column() {
          Text(batch.triggeredRules.toString() + ' 条触发')
            .fontSize(11)
            .fontColor(COLOR_PRIMARY)
          Text(batch.conflictCount.toString() + ' 处冲突')
            .fontSize(11)
            .fontColor(batch.conflictCount > 0 ? COLOR_ORANGE : COLOR_SUB)
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')

      if (this.expandedBatch === batch.id) {
        Column() {
          Text(EnvRules.describe(batch.env))
            .fontSize(11)
            .fontColor(COLOR_SUB)
            .width('100%')
            .margin({ bottom: 6 })
          ForEach(batch.steps, (step: ExecutionStep) => {
            this.StepRow(step)
          }, (step: ExecutionStep, index: number) => index.toString())
        }
        .width('100%')
        .margin({ top: 8 })
      }

      Text(this.expandedBatch === batch.id ? '收起详情' : '查看执行顺序')
        .fontSize(11)
        .fontColor(COLOR_PRIMARY)
        .width('100%')
        .margin({ top: 8 })
    }
    .padding(14)
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .borderRadius(16)
    .margin({ bottom: 10 })
    .onClick(() => {
      this.expandedBatch = this.expandedBatch === batch.id ? '' : batch.id;
    })
  }

  // ---------------- 规则编辑半模态 ----------------

  @Builder
  RuleEditorSheet() {
    Column() {
      Scroll() {
        Column() {
          Text(this.draftIsNew ? '新建规则' : '编辑规则')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
            .width('100%')

          Text('规则名称')
            .fontSize(12)
            .fontColor(COLOR_SUB)
            .width('100%')
            .margin({ top: 14, bottom: 6 })
          TextInput({ text: this.draft.name, placeholder: '例如：高温制冷' })
            .height(42)
            .fontSize(14)
            .backgroundColor('#F3F4F6')
            .borderRadius(10)
            .onChange((value: string) => {
              this.draft.name = value;
            })

          Row() {
            Text('优先级')
              .fontSize(12)
              .fontColor(COLOR_SUB)
            Blank()
            Text('P' + this.draft.priority.toString() + ' · 数值越大越先执行')
              .fontSize(11)
              .fontColor(COLOR_PRIMARY)
          }
          .width('100%')
          .margin({ top: 16, bottom: 2 })

          Slider({ value: this.draft.priority, min: 1, max: 10, step: 1 })
            .selectedColor(COLOR_PRIMARY)
            .width('100%')
            .onChange((value: number) => {
              this.draft.priority = value;
              this.touchDraft();
            })

          Row() {
            Text('条件组合')
              .fontSize(12)
              .fontColor(COLOR_SUB)
            Blank()
            Row() {
              Text('全部满足')
                .fontSize(11)
                .fontColor(this.draft.logic === LogicOp.AND ? '#FFFFFF' : COLOR_SUB)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor(this.draft.logic === LogicOp.AND ? COLOR_PRIMARY : '#F3F4F6')
                .borderRadius(8)
                .onClick(() => {
                  this.draft.logic = LogicOp.AND;
                  this.touchDraft();
                })
              Text('任一满足')
                .fontSize(11)
                .fontColor(this.draft.logic === LogicOp.OR ? '#FFFFFF' : COLOR_SUB)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .backgroundColor(this.draft.logic === LogicOp.OR ? COLOR_PRIMARY : '#F3F4F6')
                .borderRadius(8)
                .margin({ left: 8 })
                .onClick(() => {
                  this.draft.logic = LogicOp.OR;
                  this.touchDraft();
                })
            }
          }
          .width('100%')
          .margin({ top: 10 })

          Row() {
            Text('触发条件')
              .fontSize(12)
              .fontColor(COLOR_SUB)
            Blank()
            Text('+ 添加条件')
              .fontSize(11)
              .fontColor(this.draft.conditions.length >= LabConstants.MAX_CONDITIONS ? '#9CA3AF' : COLOR_PRIMARY)
              .onClick(() => {
                if (this.draft.conditions.length >= LabConstants.MAX_CONDITIONS) {
                  return;
                }
                this.draft.conditions.push({ metric: Metric.TEMPERATURE, op: CompareOp.GTE, value: 28 });
                this.touchDraft();
              })
          }
          .width('100%')
          .margin({ top: 16, bottom: 6 })

          ForEach(this.draft.conditions, (condition: RuleCondition, index: number) => {
            Column() {
              Row() {
                Select(this.metricOptions())
                  .selected(this.metricIndex(condition.metric))
                  .value(RuleRules.metricLabel(condition.metric))
                  .font({ size: 12 })
                  .layoutWeight(1)
                  .onSelect((selectIndex: number) => {
                    condition.metric = this.metricAt(selectIndex);
                    if (condition.metric === Metric.OCCUPIED) {
                      condition.value = 1;
                    }
                    this.touchDraft();
                  })
                Select(this.opOptions())
                  .selected(this.opIndex(condition.op))
                  .value(RuleRules.opLabel(condition.op))
                  .font({ size: 12 })
                  .width(66)
                  .margin({ left: 6 })
                  .onSelect((selectIndex: number) => {
                    condition.op = this.opAt(selectIndex);
                    this.touchDraft();
                  })
                if (condition.metric === Metric.OCCUPIED) {
                  Text(condition.value >= 1 ? '有人' : '无人')
                    .fontSize(12)
                    .fontColor(COLOR_TEXT)
                    .width(58)
                    .textAlign(TextAlign.Center)
                    .onClick(() => {
                      condition.value = condition.value >= 1 ? 0 : 1;
                      this.touchDraft();
                    })
                } else {
                  TextInput({ text: condition.value.toString() })
                    .type(InputType.Number)
                    .width(64)
                    .height(36)
                    .fontSize(12)
                    .textAlign(TextAlign.Center)
                    .backgroundColor('#F3F4F6')
                    .borderRadius(8)
                    .margin({ left: 6 })
                    .onChange((value: string) => {
                      condition.value = Number(value);
                    })
                }
                Text('✕')
                  .fontSize(12)
                  .fontColor(COLOR_SUB)
                  .width(28)
                  .textAlign(TextAlign.Center)
                  .onClick(() => {
                    this.draft.conditions.splice(index, 1);
                    this.touchDraft();
                  })
              }
              .width('100%')
            }
            .padding({ top: 4, bottom: 4 })
          }, (condition: RuleCondition, index: number) => 'c' + index.toString())

          Row() {
            Text('执行动作')
              .fontSize(12)
              .fontColor(COLOR_SUB)
            Blank()
            Text('+ 添加动作')
              .fontSize(11)
              .fontColor(COLOR_PRIMARY)
              .onClick(() => {
                this.draft.actions.push({ deviceId: 'ac-01', type: ActionType.POWER_ON, value: 1 });
                this.touchDraft();
              })
          }
          .width('100%')
          .margin({ top: 18, bottom: 6 })

          ForEach(this.draft.actions, (action: RuleAction, index: number) => {
            Column() {
              Row() {
                Select(this.deviceOptions())
                  .selected(this.deviceIndex(action.deviceId))
                  .value(this.deviceName(action.deviceId))
                  .font({ size: 12 })
                  .layoutWeight(1)
                  .onSelect((selectIndex: number) => {
                    if (selectIndex < this.devices.length) {
                      action.deviceId = this.devices[selectIndex].id;
                    }
                    this.touchDraft();
                  })
                Select(this.actionOptions(this.deviceType(action.deviceId)))
                  .selected(this.actionIndex(action))
                  .value(RuleRules.actionLabel(action.type))
                  .font({ size: 12 })
                  .width(96)
                  .margin({ left: 6 })
                  .onSelect((selectIndex: number) => {
                    action.type = this.actionByIndex(selectIndex, this.deviceType(action.deviceId), action);
                    this.touchDraft();
                  })
                Text('✕')
                  .fontSize(12)
                  .fontColor(COLOR_SUB)
                  .width(28)
                  .textAlign(TextAlign.Center)
                  .onClick(() => {
                    this.draft.actions.splice(index, 1);
                    this.touchDraft();
                  })
              }
              .width('100%')

              if (this.actionNeedsValue(action.type)) {
                Row() {
                  Text(action.type === ActionType.SET_TEMP ? '目标温度（16—30℃）' : '档位 / 开合度（0—100%）')
                    .fontSize(11)
                    .fontColor(COLOR_SUB)
                    .layoutWeight(1)
                  TextInput({ text: action.value.toString() })
                    .type(InputType.Number)
                    .width(72)
                    .height(34)
                    .fontSize(12)
                    .textAlign(TextAlign.Center)
                    .backgroundColor('#F3F4F6')
                    .borderRadius(8)
                    .onChange((value: string) => {
                      action.value = Number(value);
                    })
                }
                .width('100%')
                .margin({ top: 6 })
              }
            }
            .padding({ top: 4, bottom: 4 })
          }, (action: RuleAction, index: number) => 'a' + index.toString())

          Text('提示：同一设备的同一字段被多条规则写入不同值时视为冲突，优先级高的规则生效，其余动作会被跳过并记录。')
            .fontSize(11)
            .fontColor('#9CA3AF')
            .width('100%')
            .margin({ top: 16 })
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 18, right: 18, top: 8, bottom: 12 })
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Row() {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontColor(COLOR_SUB)
          .backgroundColor('#F3F4F6')
          .borderRadius(12)
          .onClick(() => {
            this.showEditor = false;
          })
        Button('保存规则')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_PRIMARY)
          .borderRadius(12)
          .margin({ left: 10 })
          .onClick(() => {
            this.saveDraft();
          })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 8, bottom: 18 })
    }
    .width('100%')
    .height('100%')
  }
}

