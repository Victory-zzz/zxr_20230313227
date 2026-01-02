// 弹窗工具类：封装系统弹窗API
import promptAction from '@ohos.promptAction';

export class CommonUtils {
  // 显示短提示弹窗（Toast）
  static showToast(message: string): void {
    promptAction.showToast({
      message: message,
      duration: 2000 // 弹窗显示2秒
    });
  }

  // 显示对话框（带标题+确定按钮）
  static showDialog(message: string): void {
    promptAction.showDialog({
      title: "操作结果",
      message: message,
      buttons: [{ text: "确定", color: "#007DFF" }]
    });
  }
}