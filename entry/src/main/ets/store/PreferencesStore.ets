/**
 * Preferences 键值存储实现。
 * Preferences 适合保存轻量的配置与状态（规则、设备、场景），读写为同步接口，
 * 写入内存后由 flush() 异步落盘，避免频繁 I/O 阻塞 UI 线程。
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LabConstants } from '../common/constants/Constants';
import { LabStorage } from './KeyValueStore';

const DOMAIN: number = 0x1A01;
const TAG: string = 'LinkLabStore';

export class PreferencesLabStorage implements LabStorage {
  private store: preferences.Preferences;

  constructor(store: preferences.Preferences) {
    this.store = store;
  }

  static async open(context: common.Context): Promise<PreferencesLabStorage> {
    let options: preferences.Options = { name: LabConstants.STORE_NAME };
    let store: preferences.Preferences = await preferences.getPreferences(context, options);
    return new PreferencesLabStorage(store);
  }

  read(key: string): string | null {
    try {
      let value: preferences.ValueType = this.store.getSync(key, '');
      if (typeof value === 'string' && value.length > 0) {
        return value;
      }
      return null;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'read %{public}s failed: %{public}s', key, JSON.stringify(err));
      return null;
    }
  }

  write(key: string, text: string): void {
    try {
      this.store.putSync(key, text);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'write %{public}s failed: %{public}s', key, JSON.stringify(err));
      throw new Error('write preferences failed');
    }
  }

  remove(key: string): void {
    try {
      this.store.deleteSync(key);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'remove %{public}s failed: %{public}s', key, JSON.stringify(err));
    }
  }

  async flush(): Promise<void> {
    try {
      await this.store.flush();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'flush failed: %{public}s', JSON.stringify(err));
      throw new Error('flush preferences failed');
    }
  }
}
