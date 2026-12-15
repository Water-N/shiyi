# 食宜 · Shiyi

用 SwiftUI 做一个能在没网时选餐、排计划、记饮食的 iPhone 应用。先决定下一餐吃什么，吃过再确认份量。计划和实际记录分别保存，修改计划不会把没吃的餐算进去。

**iOS 17+**　·　**SwiftUI / Swift Charts**　·　**简体中文**　·　**0.5.0 开源预览版**

<p>
  <img src="docs/images/today.png" width="30%" alt="今日的三个餐次和建议">
  <img src="docs/images/meals.png" width="30%" alt="按需求挑选餐食">
  <img src="docs/images/progress.png" width="30%" alt="查看近期记录与进度">
</p>

以上为同版本早期模拟器截图，使用内存样例数据。另可查看[外食](docs/images/outside.png)、[菜谱详情](docs/images/recipe-detail.png)和[食物查询](docs/images/foods.png)。

## 五分钟试用

1. 在 Mac 上用安装了 iOS 模拟器的 Xcode 打开 `Shiyi.xcodeproj`。选择共享的 `Shiyi` Scheme 和一台运行 iOS 17 或更高版本的 iPhone 模拟器，按 ⌘R。
2. 完成引导，在「今日」选择午餐。试试「换个建议」和「自己选」，也可以切换到外食场景。
3. 在菜谱库搜索「西红柿炒鸡蛋」，查看原料和预算依据。选择份量并确认记餐，回到进度页查看变化。
4. 在「我的」查看数据来源或导出记录。导出文件可能包含个人信息，请妥善保存。

基础功能使用本地数据，启动无需账号、模型密钥、额外依赖管理器或 Python。建议在全新模拟器内体验，避免与同一应用标识的既有安装共享数据。

## 里面有什么

| 模块 | 可以从这里读起 |
| --- | --- |
| 记录与计划 | [AppStore](Shiyi/AppStore.swift) 和 [Planning](Shiyi/Planning.swift) 管理计划、份量、确认记录与历史快照 |
| 食材与菜谱 | [RecipeDatabase](Shiyi/RecipeDatabase.swift) 读取 115 道菜、115 套单独计算的整餐搭配和 7,793 条食物记录 |
| 外食 | [TakeoutMenu](Shiyi/TakeoutMenu.swift) 和 [TakeoutViews](Shiyi/TakeoutViews.swift) 提供分类、搜索和自由输入 |
| 记录趋势 | [ProgressDashboard](Shiyi/ProgressDashboard.swift) 显示饮食足迹和身体记录 |
| 可选联网 | [Weather](Shiyi/Weather.swift) 和 [Assistant](Shiyi/Assistant.swift) 独立于离线选餐流程 |

## 数据与隐私

- 计划、饮食和身体记录由应用在本机保存。该项目不包含真实用户档案。若演示时需要数据，可参阅 [ShiyiApp.swift](Shiyi/ShiyiApp.swift) 中的 Debug 预览入口。
- 天气由用户主动开启。应用向 Open-Meteo 发送按 0.1 度取整的坐标。拒绝定位仍可选餐。请查看[服务条款](https://open-meteo.com/en/terms)，免费接口限定非商业用途。
- 助手地址默认为空。未配置时不可进行在线问答，菜谱使用内置版本。配置后，助手向所选服务发送问题和上下文。主动选择附加当日信息时，可能含餐食、目标和过敏原。详见[可选服务](assistant-service/README.md)。
- 食材重量、营养与成本均为参考值。过敏原标签基于示例配方，无法判断真实食材替换或交叉接触。请逐项核对实际配料。

## 如何验证

在 Xcode 中按 ⌘U 可运行单元和界面测试。命令行运行方式和环境差异见[验证说明](docs/TESTING.md)。

使用 Python 3.12 从仓库根目录运行下列命令，可独立检查配方计算、可选服务和工程结构。建议使用虚拟环境。

```sh
python -m unittest discover -s assistant-service -p 'test_*.py'
python -m pip install -r requirements-dev.txt
python tools/validate_project.py
```

## 资料与使用范围

[数据口径与上游来源](DATA-SOURCES.md) · [图片和字体](ASSETS-NOTICE.md) · [参与开发](CONTRIBUTING.md)

原创代码采用 [MIT 许可证](LICENSE)。第三方数据、字体、图片继续适用各自的许可和使用条件。
