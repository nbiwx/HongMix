# Rules for contributors and AI agents

Read `ARCHITECTURE.md` first. HongMix is used live: a regression during a show is the worst outcome, so keep changes small and behavior-neutral unless asked.

## Build and test
- Build with `bash scripts/build-cli.sh` (no Xcode project). Do not edit files while it runs.
- Run `bash scripts/test-all.sh` (add `--quick` to skip slow media tests) and `python3 -I scripts/check-i18n.py` before every PR. C core changes: also `bash scripts/test-sanitizers.sh`.
- Add a test for new logic. Pure logic goes in its own file without UI imports so `tests/<name>/run.sh` can compile it alone.

## Swift / SwiftUI
- Use `@ViewState`, never `@State`: the Command Line Tools build cannot expand the `@State` macro.
- No SwiftUI `.shadow` in the main window (it costs frames on the render path).
- No slow syscalls (file, volume, network lookups) in a SwiftUI `body`; compute elsewhere and cache.
- Do not make the main thread wait: UI stalls are visible to the operator and measured.

## Real-time threads
- Nothing that runs on the render thread or an audio I/O callback may allocate, take a contended lock, do file/network I/O or block. Use preallocated buffers and the lock-free rings (`mc_audio_ring.c`, `RealtimeAudioRing`).
- C core callbacks arrive on the core's own threads; keep them short and thread-safe.

## Behavior and compatibility
- A behavior change that could surprise a live operator goes behind an option, default off (old behavior stays the default).
- Keep project files and saved settings backward compatible: new fields optional with defaults; never rename or drop old keys without a migration.
- Each improvement bumps the last version digit (user chooses the number).

## Strings
- New UI text: `L("한국어")` plus an English entry in `Resources/en.json`. US spelling. `scripts/check-i18n.py` must pass.
- Read new English strings in every build; take Korean and English screenshots separately for releases.

## Process
- Do not push, tag or release without the owner's go-ahead. Contested changes from contributors become options.

## 中文编译仓库协作补充 V1.0

保留以上上游实时性能、构建、测试和版本要求。默认用简体中文向维护者汇报。先读 [已验证版本说明](docs/ZH_CN_VERIFIED_BUILD.md) 与 [架构](ARCHITECTURE.md)。明确的工作直接做，验收或兼容性有歧义时主动询问。

- `zh-cn` 是长期维护分支。`main` 上的补充规则不会自动出现在旧分支。维护中文构建时先核对中文基线和实际差异。保留 `zh-cn-v3.0.1-tested` 对应的源码提交与已验证资产，不直接在已验证版本上试验，不把长期分支用作合并后自动删除的临时分支。
- 各设备独立克隆。先检查分支、暂存区、`git status` 和最近提交，区分可写远端和上游。联网时先 `git fetch` 再比较分叉，离线时说明限制。上游同步、依赖升级和并行工作各用独立分支及工作区，保留他人修改。
- 仅在需要升级时，在工作分支核对语言资源、Swift 硬编码文案和构建脚本差异。分别验证翻译覆盖、打包依赖、保存的项目兼容性和直播关键路径。切勿在直播环境试验。数据迁移先用副本验证，确认备份可恢复。
- 每次大改动按上游约定使用所有者确定的版本号，递增一次，更新适用的变更日志并创建本地 Git 提交。交接与补测沿用同一版本。纯文档不改应用版本。按路径或差异块暂存，审查 `git diff --cached`，不盲用 `git add .`。
- 优先复用现有交接文档。交出方记录目标、基线、分支、代码提交号、版本、已验证项、未测项和下一步。接收方核对提交与后续差异。仅本地提交无法跨设备获取。保留上游文档结构，不提交凭据、专用 SDK、生产数据、临时报告和安装包。
- 推送、合并、打标签、发布或安装需要明确授权。删除、强推、改可见性或覆盖稳定资产须单独授权。推送后核验远端提交。开发版完成基础检查后进入测试，实机回归并获所有者确认后才可标为稳定版。独立备份源码、实测安装包、校验值与测试记录。
- 交付时报告实际变化、版本、分支、提交号、构建和实机结果、未测原因、风险及推送和发布状态。
