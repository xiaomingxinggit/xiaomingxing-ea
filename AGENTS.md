# 项目开发约定

本文件适用于整个仓库。日常沟通、界面文案和项目说明使用中文。

## 运行边界

- 保持 EA 只读。统计覆盖全账户，时钟跟随当前图表。不要引入下单、改仓、外部 DLL 或修改全局交易设置的代码。
- 默认只在仓库内编译和离线验证。安装到终端、挂载图表或读取真实账户需要用户明确要求。
- 当前按 UTC+0 服务器计算北京时间日界，USC 换算只做一次。修改统计口径时同步更新固定样本和 README。

## 源码职责

- `src/肖鸣兴-MT5.mq5` 处理生命周期和事件分发，版本号以此文件为准。
- `Stats.mqh` 读取和汇总数据，`PanelModel.mqh` 负责显示格式及拖动边界，`Panel.mqh` 管理面板和鼠标设置。
- `Clock.mqh` 处理时钟输入、倒计时和绘制，`ChartObjects.mqh` 提供共用图表对象和样式。
- `SelfChecks.mqh` 放启动自检。只用固定样本，不依赖账户、行情或 `tests/`。卸载时仅清理本实例创建的对象，恢复本实例改动的设置。

## 修改与验证

1. MQL5 文件用带 BOM 的 UTF-8，头文件使用同目录双引号引用。增删模块时同步更新 `tools/release.py` 的 `HEADERS`。
2. 修改前先补相关测试。在根目录运行 `python tools/release.py check` 和 `python -m unittest discover -s tests -v`。
3. MQL5 改动用 MetaEditor 编译主入口，检查 0 错误、0 警告。区分编译、离线检查与终端实测，说明未验证的部分。
4. 发布时重新编译后运行 `python tools/release.py package`。检查 `git diff --check`，仅提交源码、测试、工具及维护所需文档。历史版本由 Git 管理，生成物和本地备份不入库。
