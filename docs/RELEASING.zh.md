[**简体中文**](RELEASING.zh.md) | [English](RELEASING.md) · [返回 README](../README.zh.md)

# 发布指南

Fast.NET 的 17 个 NuGet 包独立维护版本。推送至 GitHub `master` 前，请先审核版本和代码。NuGet.org 不允许覆盖已经发布的版本。

## 发布前检查

1. 在受影响项目的 `.csproj` 中更新 `<Version>`。
2. 更新 [`CHANGELOG.md`](../CHANGELOG.md)、README 和模块文档。
3. 确认 `Directory.Packages.props` 中的依赖版本与目标框架一致。
4. 构建并打包全部 SDK 项目：

```bat
UploadNuget.bat pack
```

`UploadNuget.bat` 依次还原解决方案、执行 `dotnet build`，构建成功后才执行 `dotnet pack`。`pack` 模式完成打包后直接结束，不执行发布。

## 本地打包产物

所有 `.nupkg` 和 `.snupkg` 位于 `nupkgs/`，批处理文件不会递归清理已有目录。发布时会根据每个项目当前的 `PackageId` 和 `PackageVersion` 识别包，因此不会选中目录中遗留的旧版本。

发布前至少抽查：

- `.nuspec` 中的包名、版本、说明、许可证、仓库地址和依赖版本。
- `Fast.IaaS` 仅包含 `lib/netstandard2.1`。
- 其他包包含 `lib/net8.0`、`lib/net9.0` 和 `lib/net10.0`。
- 每个目标框架同时包含 DLL 与 XML API 文档。
- 符号包为 `.snupkg`。

## GitHub 自动发布

每次推送至 GitHub `master` 时，[发布工作流](../.github/workflows/publish-nuget.yml) 都会尝试推送本次 Release 构建的全部 NuGet 包。工作流不比较版本，也不预先查询 NuGet.org。每个包都通过 `dotnet nuget push --skip-duplicate` 推送，已有版本会跳过。即使只修改文档，之前漏发的包也可能在这次推送时发布。

PR 只执行 CI。推送和手动发布复用同一套还原、审计、Release 构建和打包流程。只有发布任务可向 NuGet.org 申请临时凭据。任务使用本次构建的主包和同名符号包，跳过已存在的版本，并在 Actions 摘要中列出每个包的结果。出现部分成功时请核对 NuGet.org 上的版本和符号包状态。

## GitHub Actions 首次配置

1. 在 [GitHub 仓库](https://github.com/Fast-Dotnet/Fast.NET) 的 Settings → Actions → General 启用 Actions，允许工作流引用的官方 Actions 和 `NuGet/login`。保护 `master` 和工作流文件，限制写入权限。
2. 在 Settings → Environments 创建 `nuget`。Deployment branches and tags 选择 Selected branches and tags，仅添加类型为 Branch 的 `master` 规则。全自动发布时不配置必需审批人。添加环境变量 `NUGET_USER`，填写有发布权限的个人 NuGet.org 用户名，不填邮箱或组织名。
3. 在 NuGet.org 登录后进入 Trusted Publishing，新增 GitHub Actions 策略。选择实际拥有包的个人或组织。Repository Owner 填 `Fast-Dotnet`，Repository 填 `Fast.NET`，Workflow File 填 `publish-nuget.yml`，Environment 填 `nuget`。范围建议限定为 `Fast.*`。已有包只需允许推送新版本，首次发布新包还须允许创建包。无需保存长期 API Key。
4. 将工作流同步至 GitHub 默认分支和 `master`。若从 Gitee 同步，请确认同步在 GitHub 产生了 push 事件，且没有遗漏 `.github/workflows`。首次启用时也会尝试发布所有当前版本。

参见 [NuGet Trusted Publishing](https://learn.microsoft.com/nuget/nuget-org/trusted-publishing) 和 [GitHub 环境规则](https://docs.github.com/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)。

## 通过 GitHub Actions 手动补发

安装 [GitHub CLI](https://cli.github.com/)，执行 `gh auth login --hostname github.com`，选择有仓库写入权限的账号。确认本地 `master` 与 GitHub `master` 的提交一致。

```bat
UploadNuget.GitHub.bat publish-one Fast.Cache
UploadNuget.GitHub.bat publish-all
```

双击 `UploadNuget.GitHub.bat`，脚本通过 Windows PowerShell 读取 `src` 下各个 `.csproj` 中的 `PackageId` 和 `Version`，直接显示包列表。输入编号提交单包任务，输入 `1` 提交全部包，输入 `0` 退出。提交单包后可以继续选择。

无需本地 .NET SDK 或打包产物。版本号仅供查看，GitHub Actions 从 `master` 执行 Release 构建、打包和发布。提交成功后脚本返回 `0`，最终结果以 [Actions](https://github.com/Fast-Dotnet/Fast.NET/actions/workflows/publish-nuget.yml) 为准。

也可在 Actions → Publish NuGet → Run workflow 选择 `master`，在 `package` 填包名或 `all`，保留 `expected_sha` 为空。全量会尝试发布所有当前版本。

## 从本地直接发布

双击 `UploadNuget.bat` 可选 Debug 或 Release，命令行模式默认使用 Release。仅打包使用 `UploadNuget.bat pack`。发布时脚本使用本地生成的包，直接调用 `dotnet nuget push`。它不经过 GitHub Actions，也不检查当前分支。发布前请自行确认源码、版本、构建配置和目标源。

```bat
UploadNuget.bat publish-one Fast.Cache
UploadNuget.bat publish-all
```

默认目标是 NuGet.org，可用 `NUGET_SOURCE` 指定其他源。脚本优先读取当前进程的 `NUGET_API_KEY`，未设置时交互输入。使用 PowerShell 可隐藏输入。不要把密钥写入脚本、命令历史或日志。

本地脚本按包汇总推送结果。退出码 `0` 表示成功或已存在，`2` 表示有警告但没有失败，`1` 表示失败。请核对警告涉及的主包和符号包。
