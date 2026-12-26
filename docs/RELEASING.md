[简体中文](RELEASING.zh.md) | [**English**](RELEASING.md) · [Back to README](../README.md)

# Release guide

The 17 packages are versioned independently. Review changes before pushing to GitHub `master`. NuGet.org does not allow overwriting a published version.

## Pre-release checklist

1. Update `<Version>` in every affected project.
2. Update [`CHANGELOG.md`](../CHANGELOG.md), READMEs, and module documentation.
3. Confirm that `Directory.Packages.props` versions match their target frameworks.
4. Build and pack all SDK projects:

```bat
UploadNuget.bat pack
```

`UploadNuget.bat` restores the solution, runs `dotnet build`, and runs `dotnet pack` only after the build succeeds. `pack` mode stops without publishing.

## Local artifacts

All `.nupkg` and `.snupkg` files are written to `nupkgs/`. Existing files aren't recursively deleted. The batch file identifies the current package for each project's `PackageId` and `PackageVersion`, so old package versions in the directory aren't selected for publishing.

Before publishing, inspect at least:

- Package name, version, description, license, repository URL, and dependency versions in the `.nuspec`.
- `Fast.IaaS` contains only `lib/netstandard2.1`.
- Every other package contains `lib/net8.0`, `lib/net9.0`, and `lib/net10.0`.
- Each target contains both the assembly and XML API documentation.
- Symbols use the `.snupkg` format.

## Automatic publishing on GitHub

Every push to GitHub `master` triggers the [release workflow](../.github/workflows/publish-nuget.yml) for all packages produced by that Release build. The workflow runs `dotnet nuget push --skip-duplicate` without comparing versions or querying NuGet.org first. Existing versions are skipped. Even a documentation-only push can publish previously missing packages.

Pull requests run CI only. Pushes and manual runs reuse the same restore, audit, Release build and pack steps. Only the publish job can request a short-lived NuGet credential. It pushes the packages and matching symbols built in that run, skips duplicates and reports each result in the Actions summary. For partial results, check the package and symbol status on NuGet.org.

## GitHub Actions setup

1. In [GitHub](https://github.com/Fast-Dotnet/Fast.NET), enable Actions under Settings → Actions → General. Allow the official actions used by the workflow and `NuGet/login`. Protect `master` and workflow files by restricting write access.
2. Under Settings → Environments create `nuget`. Select Selected branches and tags and add only a Branch rule for `master`. Leave required reviewers unset for automatic releases. Add the environment variable `NUGET_USER` with the individual NuGet.org username authorized to publish. Use the profile name instead of an email or organization name.
3. Under Trusted Publishing on NuGet.org, add a GitHub Actions policy for the actual package owner. Set Repository Owner to `Fast-Dotnet`, Repository to `Fast.NET`, Workflow File to `publish-nuget.yml` and Environment to `nuget`. Limit scope to `Fast.*` and new versions of existing packages. Grant new package creation only when needed. No persistent API key is required.
4. Sync the workflow to the default GitHub branch and `master`. For Gitee mirrors, verify that GitHub receives a push event and the sync includes `.github/workflows`. The first run also attempts to publish all current packages.

See [NuGet Trusted Publishing](https://learn.microsoft.com/nuget/nuget-org/trusted-publishing) and [GitHub environments](https://docs.github.com/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

## Manual publishing via GitHub Actions

Install [GitHub CLI](https://cli.github.com/) and run `gh auth login --hostname github.com` with repository write access. Ensure local `master` matches the commit on GitHub `master`.

```bat
UploadNuget.GitHub.bat publish-one Fast.Cache
UploadNuget.GitHub.bat publish-all
```

Double-click `UploadNuget.GitHub.bat` to list the `PackageId` and `Version` values read by Windows PowerShell from the `.csproj` files under `src`. Enter a package number to dispatch one package, `1` for all packages or `0` to exit. You can select another package after each single-package dispatch.

No local .NET SDK or package artifacts are required. Versions are displayed for reference. GitHub Actions builds, packs and publishes from `master` in Release mode. Exit code `0` after dispatch indicates that GitHub accepted the request. Check [Actions](https://github.com/Fast-Dotnet/Fast.NET/actions/workflows/publish-nuget.yml) for the actual release result.

Alternatively, open Actions → Publish NuGet → Run workflow, select `master`, enter a package ID or `all` in `package`, and leave `expected_sha` empty. Selecting all attempts every current package version.

## Push directly from the local machine

Double-click `UploadNuget.bat` to choose Debug or Release. Command-line runs use Release. Use `UploadNuget.bat pack` for packaging only. For publishing, the script runs `dotnet nuget push` on local packages. It bypasses GitHub Actions and does not check the current branch. Verify the source revision, versions, build configuration and destination before pushing.

```bat
UploadNuget.bat publish-one Fast.Cache
UploadNuget.bat publish-all
```

The default destination is NuGet.org. Set `NUGET_SOURCE` to use another feed. The script reads `NUGET_API_KEY` from the process environment or prompts for it if unset. PowerShell enables hidden input. Keep credentials out of scripts, command history and logs.

The local script reports results per package. Exit code `0` means success or a skipped duplicate, `2` means warnings without failures, and `1` means failure. Check both the package and its symbols for any warnings.
