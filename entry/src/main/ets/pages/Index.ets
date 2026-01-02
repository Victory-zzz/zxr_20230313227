@Entry
@Component
struct Index {
  build() {
    Column() {
      Text('联动实验室')
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
