# 图片与图标说明

餐食图片取自以下 Unsplash 图片地址，仅用于示例搭配展示。图片已随工程本地打包，不在运行时加载外部图片。

- `MealBowl`：https://images.unsplash.com/photo-1547592180-85f173990554
- `MealSalmon`：https://images.unsplash.com/photo-1467003909585-2f8a72700288
- `MealVegetables`：https://images.unsplash.com/photo-1512621776951-a57141f2eefd
- `MealBreakfast`：https://images.unsplash.com/photo-1490645935967-10de6ba17061

来源条款：https://unsplash.com/license

图标是为这个示例绘制的叶片图形。界面功能图标使用 iOS 内置 SF Symbols。

## 图片的使用范围

餐食图用于搭配示例。新菜谱使用系统分类图形。欢迎页使用 MealVegetables，鱼类搭配可使用 MealSalmon。图片不用于判定配方、食材克重或过敏原。项目不包含 HowToCook 的照片。

启动页的陶碗静物图 LaunchCeramic 由 ImageGen 生成，仅作应用插画。系统 SF Symbols 由 iOS 提供，未将符号库打包进项目。

## 字体

启动字形源自 [Google Fonts 的 Noto Serif SC](https://github.com/google/fonts/tree/2e61f4355afd22b801791b0df176065082423b87/ofl/notoserifsc)，源提交 `2e61f4355afd22b801791b0df176065082423b87`，采用 SIL Open Font License 1.1。仅保留启动文案所需字符、固定 Light 300 字重，并将派生字体重命名为 `Shiyi Launch Serif` / `ShiyiLaunchSerif-Light`。完整许可随 `Shiyi/LaunchFont-OFL.txt` 打包，原始版权信息保留在字体内。

字体子集为 9,484 字节，生成脚本 `tools/prepare_launch_font.py` 校验固定源文件摘要后再处理。重新生成需安装 `fonttools==4.69.1` 到本机 `.validation/python`，再运行该脚本；普通 iOS 编译使用已提交字体，不下载字体或图片。
## 数据及参考

菜谱、营养成分与天气来源见 [数据说明](DATA-SOURCES.md)。应用随附 [数据声明](Shiyi/DataSources.txt) 和 [字体许可](Shiyi/LaunchFont-OFL.txt)。

进度可视化参考了 MIT 许可的 [MMHeatmap](https://github.com/s-n-1-0/MMHeatmap/tree/89389d9ec974d9bb3573e1fc200826a778304172) 与 [Swift Charts Examples](https://github.com/jordibruin/Swift-Charts-Examples/tree/5134bcfff65ce169ef0b23412d95daef383ea537) 的日历热图和可访问图表思路。食宜独立实现数据聚合、触控日历和系统图表，没有复制或分发这些项目的源码、随机示例数据、图片或依赖包。
