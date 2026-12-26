@echo off
setlocal EnableExtensions DisableDelayedExpansion

for /f "tokens=2 delims=:" %%C in ('chcp') do set "ORIGINAL_CODE_PAGE=%%C"
set "ORIGINAL_CODE_PAGE=%ORIGINAL_CODE_PAGE: =%"

chcp 936 >nul
REM 本脚本使用 Windows 简体中文代码页（CP936/GBK），避免 CMD 在 UTF-8 代码页下解析中文批处理时出现异常。

REM 固定在脚本所在的仓库根目录执行，避免从其他目录启动时找不到解决方案。

pushd "%~dp0" >nul
if errorlevel 1 (
    call :WriteStatus Red "[错误] 无法进入脚本所在目录：%~dp0"
    if defined ORIGINAL_CODE_PAGE chcp %ORIGINAL_CODE_PAGE% >nul
    endlocal & exit /b 1
)

set "RUN_MODE=%~1"
set "REQUESTED_PACKAGE_ID=%~2"
set "NEXT_PACKAGE_INDEX=11"
set "UPLOAD_SELECTION="
set "SELECTED_PACKAGE="
set "EXIT_CODE=0"
set "DISPATCH_COUNT=0"
set "GITHUB_REPOSITORY_NAME=Fast-Dotnet/Fast.NET"
set "PUBLISH_WORKFLOW=publish-nuget.yml"

if not defined RUN_MODE goto :ListPackages
if /i "%RUN_MODE%"=="publish-all" (
    set "UPLOAD_SELECTION=1"
    goto :ListPackages
)
if /i "%RUN_MODE%"=="publish-one" (
    if defined REQUESTED_PACKAGE_ID goto :ListPackages
    echo [错误] 请指定 PackageId，例如 %~nx0 publish-one Fast.Cache
    goto :DispatchFailed
)
if /i "%RUN_MODE%"=="pack" (
    echo 仅在本地打包请使用 UploadNuget.bat pack
    goto :DispatchFailed
)
call :ShowUsage
goto :DispatchFailed

:ListPackages
where powershell.exe >nul 2>&1
if errorlevel 1 (
    echo [错误] 读取项目文件需要 Windows PowerShell。
    goto :DispatchFailed
)

echo Fast.NET GitHub Actions 发布工具
echo.
echo 项目包名和版本：

REM 只读取项目 XML，不执行 MSBuild。完整读取后才输出清单，避免误用部分结果。
set "READ_PROJECTS=$ErrorActionPreference = 'Stop'; $packages = @{};"
set "READ_PROJECTS=%READ_PROJECTS% foreach ($file in (Get-ChildItem -LiteralPath src -Recurse -File -Filter '*.csproj')) {"
set "READ_PROJECTS=%READ_PROJECTS% $xml = [xml]::new(); $xml.Load($file.FullName); $props = $xml.Project.PropertyGroup;"
set "READ_PROJECTS=%READ_PROJECTS% if ($props.IsPackable -eq 'false') { continue };"
set "READ_PROJECTS=%READ_PROJECTS% $id = $props.PackageId; $version = $props.Version;"
set "READ_PROJECTS=%READ_PROJECTS% if ($id -notmatch '\A[A-Za-z0-9._-]+\z' -or $version -notmatch '\A[0-9][A-Za-z0-9.+_-]*\z') { throw $file.FullName };"
set "READ_PROJECTS=%READ_PROJECTS% $packages.Add($id, $version) };"
set "READ_PROJECTS=%READ_PROJECTS% foreach ($id in ($packages.Keys | Sort-Object)) { $id + ' ' + $packages[$id] }"
for /f "tokens=1,2" %%I in ('powershell.exe -NoLogo -NoProfile -NonInteractive -Command "%READ_PROJECTS%"') do call :RegisterProjectPackage "%%I" "%%J"

if "%NEXT_PACKAGE_INDEX%"=="11" (
    call :WriteStatus Red "[错误] 无法读取可发布项目，请检查 src 下的 PackageId 和 Version。"
    goto :DispatchFailed
)
set /a MAX_PACKAGE_INDEX=NEXT_PACKAGE_INDEX-1
if /i "%RUN_MODE%"=="publish-all" goto :PreparePublish
if /i "%RUN_MODE%"=="publish-one" (
    if defined SELECTED_PACKAGE goto :PreparePublish
    call :WriteStatus Red "[错误] 未找到指定的 PackageId：%REQUESTED_PACKAGE_ID%"
    goto :DispatchFailed
)

:SelectPublishMode
echo.
echo 请选择发布方式（GitHub master 分支，远程始终使用 Release 构建）：

echo [0] 退出，不再提交发布任务

echo [1] 提交 GitHub 全量发布任务

echo [11-%MAX_PACKAGE_INDEX%] 提交 GitHub 单包发布任务

call :ReadNumericSelection
if errorlevel 1 (
    call :WriteStatus Red "[错误] 请输入有效的数字选项。"
    goto :SelectPublishMode
)

if "%UPLOAD_SELECTION%"=="0" goto :SkipPublish

if "%UPLOAD_SELECTION%"=="1" goto :PreparePublish

call set "SELECTED_PACKAGE=%%PACKAGE_%UPLOAD_SELECTION%%%"
if not defined SELECTED_PACKAGE (
    call :WriteStatus Red "[错误] 包序号不存在：%UPLOAD_SELECTION%"
    goto :SelectPublishMode
)

:PreparePublish
REM 仅在提交任务时检查 GitHub CLI 和 master 分支，查看清单无需登录。

where gh >nul 2>&1
if errorlevel 1 (
    call :WriteStatus Red "[错误] 未找到 GitHub CLI，请安装 gh 并执行 gh auth login --hostname github.com。"
    goto :DispatchFailed
)
set "LOCAL_BRANCH="
set "LOCAL_SHA="
for /f "delims=" %%B in ('git branch --show-current') do set "LOCAL_BRANCH=%%B"
if not "%LOCAL_BRANCH%"=="master" (
    call :WriteStatus Red "[错误] 仅允许从 master 分支触发发布。"
    goto :DispatchFailed
)
for /f "delims=" %%H in ('git rev-parse --verify HEAD') do set "LOCAL_SHA=%%H"
if not defined LOCAL_SHA goto :DispatchFailed
git diff --quiet HEAD -- src Directory.Build.props Directory.Packages.props Fast.NET.sln global.json NuGet.Config README.md README.zh.md LICENSE Fast.png .github/workflows
if errorlevel 1 (
    call :WriteStatus Red "[错误] 请先确认版本和源码已提交并同步到 GitHub master。"
    goto :DispatchFailed
)
if "%UPLOAD_SELECTION%"=="1" set "SELECTED_PACKAGE=all"
echo.
echo 正在提交 GitHub Actions 发布任务：%SELECTED_PACKAGE% ^(master / Release^)

gh workflow run "%PUBLISH_WORKFLOW%" --repo "%GITHUB_REPOSITORY_NAME%" --ref master -f "package=%SELECTED_PACKAGE%" -f "expected_sha=%LOCAL_SHA%"
if errorlevel 1 (
    call :WriteStatus Red "[错误] 任务提交失败，请检查 gh auth status、仓库权限和工作流配置。"
    goto :DispatchFailed
)
set /a DISPATCH_COUNT+=1
call :WriteStatus Green "[已提交] %SELECTED_PACKAGE% 的发布任务已提交，请在 Actions 中查看最终结果。"
echo https://github.com/%GITHUB_REPOSITORY_NAME%/actions/workflows/%PUBLISH_WORKFLOW%
if defined RUN_MODE goto :Finish
if "%UPLOAD_SELECTION%"=="1" goto :Finish
goto :SelectPublishMode

:DispatchFailed
set "EXIT_CODE=1"
goto :Finish

:SkipPublish
echo.
echo 已提交 %DISPATCH_COUNT% 个远程发布任务。

goto :Finish

:RegisterProjectPackage
set "PACKAGE_%NEXT_PACKAGE_INDEX%=%~1"
echo [%NEXT_PACKAGE_INDEX%] %~1 %~2
set /a NEXT_PACKAGE_INDEX+=1
if /i "%RUN_MODE%"=="publish-one" if /i "%~1"=="%REQUESTED_PACKAGE_ID%" set "SELECTED_PACKAGE=%~1"
exit /b 0

:ReadNumericSelection
REM 仅接受纯数字，避免无效序号进入动态变量查询。

setlocal EnableDelayedExpansion
set "INPUT_VALUE="
set /p "INPUT_VALUE=请输入选项："
if not defined INPUT_VALUE (
    endlocal
    exit /b 1
)

for /f "delims=0123456789" %%A in ("!INPUT_VALUE!") do (
    endlocal
    exit /b 1
)

endlocal & set "UPLOAD_SELECTION=%INPUT_VALUE%"
exit /b 0

:WriteStatus
REM 文本通过环境变量传入 PowerShell，避免把消息内容当作命令解析。

setlocal DisableDelayedExpansion
set "FAST_NUGET_STATUS_COLOR=%~1"
set "FAST_NUGET_STATUS_TEXT=%~2"

powershell.exe -NoLogo -NoProfile -NonInteractive -Command "$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::GetEncoding(936); $useColor = -not [Console]::IsOutputRedirected; $originalColor = [Console]::ForegroundColor; try { if ($useColor) { [Console]::ForegroundColor = [ConsoleColor]$env:FAST_NUGET_STATUS_COLOR }; [Console]::WriteLine($env:FAST_NUGET_STATUS_TEXT) } finally { if ($useColor) { [Console]::ForegroundColor = $originalColor } }" 2>nul
if errorlevel 1 goto :WriteStatusPlain
endlocal & exit /b 0

:WriteStatusPlain
echo %FAST_NUGET_STATUS_TEXT%
endlocal & exit /b 0

:ShowUsage
echo 由 GitHub Actions 从 master 构建、打包并发布。

echo   %~nx0                          查看包名和版本，选择发布范围
echo   %~nx0 publish-all              提交 GitHub 全量发布任务
echo   %~nx0 publish-one Fast.Cache   提交 GitHub 单包发布任务

exit /b 0

:Finish
popd

if defined CI goto :Exit
if defined NO_PAUSE goto :Exit

echo.
pause

:Exit
if defined ORIGINAL_CODE_PAGE chcp %ORIGINAL_CODE_PAGE% >nul
endlocal & exit /b %EXIT_CODE%
