# GMInject — 悬浮窗版（内嵌全道具，点击刷出）

## 功能
- 注入游戏后右上角出现悬浮按钮 **「GM」**，可拖动
- 点击弹出全屏道具面板，内置 **1648 条道具**（`gm_items.h`），支持**按名称/代码搜索**，**点击直接刷出**
- 仍兼容 `GMConfig.json` 配置驱动（`enabled:true` 时启动自动执行 actions）

## 最省事流程（两步）

**第 1 步：上传**
- 右键 `push-to-github.ps1` →「使用 PowerShell 运行」（先改里面的仓库地址）
- 或手动：`git init && git add -A && git commit -m "GMInject" && git branch -M main && git remote add origin <仓库> && git push -u origin main`
- 仓库设 **Public**

**第 2 步：编译**
- GitHub → Actions → `build-dylib` → **Run workflow** → runner 选 `macos-13` → Run
- Artifacts 下载 `GMInject.dylib`（+ `GMInject.deb`）

## 文件说明
| 文件 | 作用 |
|---|---|
| `GMInject.m` | dylib 源码（悬浮窗 + IL2CPP 反射 + 配置驱动） |
| `gm_items.h` | 内嵌 1648 条道具清单（自动生成，勿手改） |
| `gm_offsets.h` | 占位头（反射模式用不到） |
| `build.sh` / `Makefile` | 编译链 |
| `.github/workflows/build-dylib.yml` | 编译 + 打 deb（隐藏目录，别漏传） |
| `GMConfig.json` | 配置驱动示例（只加检阅车） |
| `GMConfig_数值验证.json` | 数值验证用 |
| `GMInject.plist` | 越狱注入 filter |
| `push-to-github.ps1` | 一键上传脚本 |

## 卡在 "Starting job"
GitHub macOS runner 排队，不是配置问题。换 runner 标签（macos-14/15/macos-latest）、查 Billing 配额、错峰、或借 Mac `bash build.sh`。

## 拿到 dylib 后怎么用
1. **注入**（iOS 16 rootless 越狱）
   - 装 `GMInject.deb`（Sileo/Filza），自动落位 `/var/jb/Library/MobileSubstrate/DynamicLibraries/`
   - 或 Filza 手动放 `GMInject.dylib` + `GMInject.plist` 到该目录，权限 0755/0644，respring
2. **冷启动游戏**，右上角出现「GM」悬浮按钮
3. 点「GM」→ 搜索框输入道具名或代码（如 `挑战币`/`PKCoin`/`能量棒`）→ 点击条目 → 直接刷出（默认数量 999）
4. 看 `Documents/GMInject.log`：`il2cpp_* 绑定: OK` 表示反射链路正常

## 说明
- 道具清单已内嵌进 dylib，**不需要再放 GMConfig.json 也能用悬浮窗**
- 默认刷出数量 999；`GMInject.m` 里 `g_ui_count` 可改
- 若 `AddItem` 失败（日志 `未找到 AddItem`），把 `GMConfig.json` 设 `"probe":true` 跑一次，看日志里真实方法名再调整
