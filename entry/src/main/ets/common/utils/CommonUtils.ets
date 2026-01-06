/**
 * 通用工具：Toast 提示与时间格式化。
 */
import { promptAction } from '@kit.ArkUI';

export class CommonUtils {
  static toast(message: string): void {
    try {
      promptAction.showToast({ message: message, duration: 2000 });
    } catch (err) {
      // 提示失败不应影响主流程
    }
  }

  static pad2(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  /** 时间戳 → MM-dd HH:mm，用于日志列表 */
  static formatTime(timestamp: number): string {
    let date: Date = new Date(timestamp);
    return CommonUtils.pad2(date.getMonth() + 1) + '-' + CommonUtils.pad2(date.getDate()) + ' ' +
      CommonUtils.pad2(date.getHours()) + ':' + CommonUtils.pad2(date.getMinutes());
  }

  static formatFullTime(timestamp: number): string {
    let date: Date = new Date(timestamp);
    return date.getFullYear().toString() + '-' + CommonUtils.pad2(date.getMonth() + 1) + '-' +
      CommonUtils.pad2(date.getDate()) + ' ' + CommonUtils.pad2(date.getHours()) + ':' +
      CommonUtils.pad2(date.getMinutes()) + ':' + CommonUtils.pad2(date.getSeconds());
  }
}
