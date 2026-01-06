/**
 * 键值存储抽象。
 * 业务层只依赖 LabStorage 接口，真实运行时由 PreferencesLabStorage 实现，
 * 单元测试中换成 MemoryLabStorage，从而在没有设备的环境中验证"保存—重载"逻辑。
 */
export interface LabStorage {
  read(key: string): string | null;
  write(key: string, text: string): void;
  remove(key: string): void;
  flush(): Promise<void>;
}

export class MemoryLabStorage implements LabStorage {
  private data: Map<string, string> = new Map<string, string>();
  private failWrite: boolean = false;

  static create(): MemoryLabStorage {
    return new MemoryLabStorage();
  }

  read(key: string): string | null {
    let value: string | undefined = this.data.get(key);
    if (value === undefined) {
      return null;
    }
    return value;
  }

  write(key: string, text: string): void {
    if (this.failWrite) {
      throw new Error('mock storage write failed');
    }
    this.data.set(key, text);
  }

  remove(key: string): void {
    this.data.delete(key);
  }

  async flush(): Promise<void> {
    await Promise.resolve();
  }

  /** 测试辅助：预置一段原始文本，用于模拟损坏数据 */
  seed(key: string, text: string): void {
    this.data.set(key, text);
  }

  /** 测试辅助：让后续写入抛错，模拟存储异常 */
  setFailWrite(fail: boolean): void {
    this.failWrite = fail;
  }

  size(): number {
    return this.data.size;
  }
}
