# 联动实验室 DormLink Lab

> 鸿蒙高级应用开发工程师认证 · 期末大作业 · 主题三：联动实验室——智能宿舍自动化规则编排 App
> 独立完成：张祥瑞（学号 20230313227，23物联2） · GitHub：Victory-zzz

一款面向智能宿舍管理的自动化规则编排应用：学生自定义「满足条件时执行设备动作」的联动规则，
用可调模拟环境检验规则效果，冲突控制按优先级裁决并留痕，全部数据本地持久化、重启可恢复。

## 1. 功能一览

| 大作业要求 | 本作品实现 |
| --- | --- |
| ≥4 类可控制设备 | 5 类 6 台：照明（主照明/学习台灯）、空调、窗帘、插座、循环扇 |
| ≥3 项可调模拟环境数据 | 4 项：温度（5—40℃）、湿度（0—100%）、光照（0—2000lx）、是否有人 |
| 新增/修改/启停 ≥4 条规则 | 内置 6 条（5 启用 + 1 停用），支持新增、编辑、启停、删除，上限 20 条 |
| 1 条由两个条件共同决定的规则 | R-003「归寝启明」与 R-004「夜间柔光」均为 AND 双条件 |
| 规则引擎按实际输入计算 | core/RuleEngine：校验 → 排序（优先级→创建时间→规则号）→ 逐条求值 → 动作执行 |
| 记录触发条件、设备变化、执行顺序 | 每一步记录 seq/条件文本/设备前后状态/状态；汇总为批次 |
| 冲突控制明确处理 | 同设备同字段不同写入 = 冲突；高优先级生效，低优先级动作跳过并记录原因 |
| ≥2 组环境场景模拟演练 | 内置 3 组（夏日午后/冬夜归寝/空寝无人）+ 自定义保存 |
| 保存设备设置、规则、执行记录 | 规则/设备/环境/场景 → Preferences；执行日志 → RDB（run_batch / run_step 两表） |
| 退出重启恢复 | 启动时 LabRepository.load() 校验并恢复；损坏数据自动回退默认并提示 |

## 2. 开发环境

- DevEco Studio 6.0.1 Release（6.0.1.249）
- HarmonyOS SDK 6.0.1(21) / API 21，ArkTS 严格模式（strictMode 开启）
- 测试框架：@ohos/hypium 1.0.24（Local Unit Test）
- 真机/模拟器：HarmonyOS 6.0.1（模拟器需启用 Hyper-V/WHPX；项目路径请勿包含中文）

## 3. 目录结构

```
DormLinkLab/
├── AppScope/                  # 应用级配置（包名 com.victoryzzz.dormlink）
├── entry/src/main/ets/
│   ├── common/                # 常量与工具（错误码、Toast、时间格式化）
│   ├── model/                 # 数据模型：Rule / Device / Env / Scenario / Execution
│   ├── core/                  # 业务核心：RuleEngine、ConditionEvaluator、ConflictResolver
│   ├── store/                 # 持久化：Preferences 实现、RDB 日志、仓库层（含校验回退）
│   ├── service/LabService.ets # 应用服务：仓库+引擎编排，页面唯一入口
│   └── pages/Index.ets        # 主页面：四个 Tab + 规则编辑 bindSheet
├── entry/src/test/            # 38 条 Local Unit Test（正常/边界/异常）
├── docs/                      # 软件需求说明书、截图清单
└── build-profile.json5        # targetSdk 6.0.1(21)，strictMode
```

## 4. 运行方法

1. DevEco Studio 打开本项目（建议放在纯英文路径，如 `D:\DormLinkLab`）。
2. 首次运行：File → Project Structure → Signing Configs 勾选 Automatically generate signature（需登录华为账号），或配置自己的签名材料。
3. 连接真机或启动模拟器，点击 Run `entry`。
4. 模拟器要求：控制面板启用 Hyper-V/WHPX（Windows 功能 → Hyper-V 平台），否则启动报 HYPER_V_ERROR。

常用操作路径：概览页拖环境滑块 → 规则页查看实时冲突提示 → 演练页运行「冬夜归寝」观察冲突裁决 →
日志页展开批次查看执行顺序 → 退出应用重新打开，数据原样恢复。

## 5. 测试方法

- DevEco：右键 `entry/src/test` → Run 'Local Unit Test'（宿主机运行，无需设备）。
- 命令行（Windows）：
  ```
  set NODE_HOME=<DevEco Studio>\tools\node
  set DEVECO_SDK_HOME=<DevEco Studio>\sdk
  set JAVA_HOME=<DevEco Studio>\jbr
  hvigorw test --mode module -p module=entry@default -p product=default
  ```
- 38 条用例覆盖正常（触发/顺序/冲突裁决）、边界（阈值等于、上下限裁剪、浮点容差）与异常
  （NaN、越界、空条件、离线、损坏 JSON 回退、日志清空）。核心层行覆盖率约 87.4%。
- 每次运行生成覆盖率报告：`entry/.test/default/outputs/test/reports/index.html`。
- 最近一次完整测试日志：`docs/test-run.log`（38 条用例全部通过，exit 0）。

## 6. 截图与录屏

- 真实运行截图（Mate 70 Pro 模拟器，HarmonyOS 6.0.1 / API 21）已存入 `docs/screenshots/`，共 6 张，
  覆盖：概览冲突提示、规则页冲突横幅、演练结果、日志明细、演练后概览、杀进程重启恢复；
- 报告中的图 6.1 / 图 6.2 由上述真实截图合成；
- 录屏建议按 `docs/截图清单.md` 末尾的脚本录制，命名 `演示-20230313227-张祥瑞.mp4` 放入 `docs/video/`。

## 7. 设计说明（摘要）

- 引擎纯函数化：RuleEngine 不接触 UI/存储/系统时间，全部输入经参数传入 → 测试可完全复现演练。
- 冲突语义：两条规则对同一设备同一字段写入不同值才构成冲突；写入相同值不算冲突。
- 持久化双通道：Preferences 存轻量状态（JSON 文本），RDB 存结构化日志；RDB 打不开时降级内存并提示。
- 数据防御：读取时逐字段类型校验，损坏即回退默认值并标记 recovered，绝不让坏数据崩掉首页。

## 8. 许可证

MIT License
