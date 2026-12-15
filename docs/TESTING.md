# 验证食宜

从仓库根目录执行命令。代码中的 56 个单元测试方法和 20 个界面测试方法是源码统计，运行结果以 Xcode 当次输出为准。

## 先检查本地数据

在 Python 3.12 环境运行 `python -m unittest discover -s assistant-service -p 'test_*.py'`。测试使用临时文件和回环地址上的模拟服务，不需要真实模型账号。若本机设置了代理，请为 localhost 和 127.0.0.1 保留直连。

`python -m pip install -r requirements-dev.txt` 安装可选校验工具。运行 `python tools/validate_project.py` 可核对 Swift 语法树、工程文件引用、资源和隐私清单。结果在 `.validation/report.json`，不会进入 Git。

## 本地 iOS 测试

在 Mac 上选择可用的模拟器。将以下命令中的占位符替换为本机模拟器的 UDID。使用单独的测试模拟器，避免影响现有数据。

```sh
xcodebuild -project Shiyi.xcodeproj -scheme Shiyi -showdestinations
xcodebuild -project Shiyi.xcodeproj -scheme Shiyi \
  -destination 'platform=iOS Simulator,id=YOUR_SIMULATOR_UDID' \
  -derivedDataPath build/DerivedData -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO test
```

- [业务测试](../ShiyiTests/AppStoreTests.swift) 包括计划与实吃分离、营养汇总和记录恢复。
- [界面测试](../ShiyiUITests/MealFlowTests.swift) 包括餐次操作、进度页、天气授权及拒绝流程。
- 试用时可以关闭网络检查选餐和记录，再拒绝天气权限，确认核心功能仍可用。

## 可选的自动化

[手动工作流](../.github/workflows/verify.yml) 在开发者主动运行时先做本地测试，再在 macOS 上调用 [模拟器脚本](../tools/ci_macos.py)。该脚本针对专用构建环境，会修改构建副本中的 Info.plist、启动并关闭模拟器、设置外观和状态栏，生成本地截图与报告。默认使用 Xcode 26.3，运行前检查所选镜像是否提供对应版本。工作流没有配置自动发布或上传构建产物。
