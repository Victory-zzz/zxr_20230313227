/**
 * 演练场景模型。
 * 内置 3 组环境场景覆盖"高温""归寝低照度""无人"三类典型情况，
 * 用户也可以把当前环境保存为自定义场景，统一存入 Preferences。
 */
import { EnvSnapshot, EnvRules } from './EnvModel';

export interface EnvScenario {
  id: string;
  name: string;
  note: string;
  env: EnvSnapshot;
  builtin: boolean;
}

export const BUILTIN_SCENARIOS: EnvScenario[] = [
  {
    id: 'S-SUMMER', name: '夏日午后', note: '高温高照度，验证制冷与遮阳', builtin: true,
    env: { temperature: 32.5, humidity: 62, lux: 950, occupied: true, updatedAt: 0 }
  },
  {
    id: 'S-NIGHT', name: '冬夜归寝', note: '低照度有人，触发照明冲突用例', builtin: true,
    env: { temperature: 9, humidity: 38, lux: 15, occupied: true, updatedAt: 0 }
  },
  {
    id: 'S-EMPTY', name: '空寝无人', note: '无人环境，验证节能与关窗', builtin: true,
    env: { temperature: 26, humidity: 55, lux: 200, occupied: false, updatedAt: 0 }
  }
];

export class ScenarioRules {
  static clone(scenario: EnvScenario): EnvScenario {
    let copy: EnvScenario = {
      id: scenario.id, name: scenario.name, note: scenario.note,
      env: EnvRules.clone(scenario.env), builtin: scenario.builtin
    };
    return copy;
  }

  static cloneAll(scenarios: EnvScenario[]): EnvScenario[] {
    let list: EnvScenario[] = [];
    for (let i = 0; i < scenarios.length; i++) {
      list.push(ScenarioRules.clone(scenarios[i]));
    }
    return list;
  }

  static summary(scenario: EnvScenario): string {
    return EnvRules.describe(scenario.env);
  }
}
