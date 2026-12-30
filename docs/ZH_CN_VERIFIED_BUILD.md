# HongMix 中文版 · 已验证版本说明

本仓库是 [HongMix/HongMix](https://github.com/HongMix/HongMix) 的**简体中文编译分支**，用于在 Apple Silicon Mac 上构建中文界面的 HongMix。

## 已验证资产（请勿随意覆盖）

| 项 | 值 |
|---|---|
| 备份 Tag | `zh-cn-v3.0.1-tested` |
| 对应 Commit | `9c60c1f1`（`zh-cn` 分支当前 HEAD） |
| 上游基线 | `v3.0.1` |
| 中文提交 | 4 条 `zh:` 汉化提交 |
| 验证状态 | 已通过真实设备运行与 bug 回归测试，可作为稳定版使用 |

获取该版本：

```sh
git fetch --tags
git checkout zh-cn-v3.0.1-tested
```

## 包含内容

- `Resources/zh.json`、`Resources/zh-hardcoded.json`：简体中文语言资源与硬编码文案映射
- `Sources/App/...` 等约 50 个文件的本地化改动（UI 文案、工具栏、标题、回放等）
- `scripts/build-cli.sh`、`scripts/bundle-dylibs.sh`：中文版构建与依赖打包调整

## 与上游的关系

- 上游最新为 `v3.0.6`；本分支仍基于 `v3.0.1`，**尚未同步上游后续版本**（有意为之：稳定性优先）。
- `main` 分支基本跟随上游，含少量仓库维护提交（`.gitignore`、CI 最小权限）；中文内容集中在 `zh-cn`。
- 上游发布新版本后如需跟进：先备份当前 `zh-cn` tag，再基于上游新 tag 建独立工作分支做汉化 rebase 与补翻译，经过编译和实机回归测试通过后才切换分支并打新 tag。

## 构建中文版

参考上游 `README.md` 的 Build from source 与 `docs/BUILDING.md`，在该 tag 或 `zh-cn` 分支上执行构建；CI 配置见 `.github/workflows/ci.yml` 与 `build-dmg.yml`。

## 许可与声明

本项目为上游 HongMix 的中文编译分支，MIT 许可与第三方声明沿用上游（见 `LICENSE`、`docs/THIRD-PARTY-NOTICES.txt`）。本仓库 Release 用于标记已验证中文版本，安装包以实际构建产物为准。
