# GIT-001 决策记录

状态：`DONE`

## 已决定

- 使用 `main` 作为默认分支。
- 首次提交不包含 `.build/`、DerivedData、Xcode 用户状态、环境文件或签名材料。
- 推送前由安全审查 Agent 和 Reviewer 针对实际暂存内容复审。
- 不默认创建公开仓库；必须获得明确远程目标和可见性。

## 完成门禁

- 首次 commit 已创建且作者身份正确。
- `origin` 指向用户确认的 GitHub 仓库。
- 推送后的远端 `main` commit 与本地 `HEAD` 一致。
- 工作区状态、排除清单和最终独立审查结果已记录。

## 结果

- 本地默认分支：`main`。
- 远程：`origin` → `https://github.com/xiaoshitou150/OmniShelf.git`。
- 首次基线提交：`6a46252`。
- `.build/`、DerivedData、Xcode 用户状态和凭据材料未进入仓库。
