# 应用内更新与下载加速

## 当前行为

- 未配置自有镜像时，从 GitHub Releases 获取版本与校验值；优先读取接口内的 `digest`，缺少时兼容原有 `.sha256` 文件。
- APK 默认经 GHFast 公共中转下载，失败时回退 GitHub。更新弹窗提供“GitHub 直连”，可完全跳过加速源。配置自有镜像后，顺序是自有镜像 → 公共中转 → GitHub。
- 根据 Dart VM 当前实际运行的 Android ABI 选择对应安装包；无法识别或该版本没有对应包时使用通用 APK。这样不会把其他架构的 APK 发给当前设备。
- 配置镜像后，先请求镜像的 `latest.json`（5 秒超时），失败或清单无效时回退 GitHub API。
- APK 优先从镜像下载，连接超时（15 秒）、连续 30 秒没有实际字节、HTTP 错误或完整性校验失败时尝试 GitHub 的同一文件。切换时重新下载，不跨源拼接部分文件。
- 有备用源时还会识别持续低速：先预热 10 秒，再按最近 10 秒的速度判断；连续 15 秒低于 32 KiB/s 时切换。已下载达到 80% 或剩余不超过 2 MiB 时保留当前进度，最后一个源不会因低速被中断。
- 下载进度显示百分比和本次线路的平均速度。下载期间可明确取消，返回键或点击弹窗外部不会隐藏进度。
- SHA-256 通过后才调用系统安装页；完成未知来源授权或取消系统安装后，都可点“重试安装”复用已校验的缓存 APK，无须重新下载。
- APK 保存在应用私有缓存，取消和失败会清理部分文件。当前不支持跨进程断点续传。

## 构建与旧版本兼容

每个正式版本分发以下安装包，均使用同一个正式签名、`versionName` 和 `versionCode`：

| 文件 | 用途 |
|---|---|
| `hormone-vX.Y.Z-android.apk` | 通用包，供旧版更新器和未知架构使用 |
| `hormone-vX.Y.Z-arm64-v8a.apk` | ARM 64 位 |
| `hormone-vX.Y.Z-armeabi-v7a.apk` | ARM 32 位 |
| `hormone-vX.Y.Z-x86_64.apk` | x86 64 位 |

分架构文件名不含 `android`，以兼容旧版更新器对该词的优先选择规则。不要删除或重命名通用包。

构建脚本分别使用 `--target-platform`，不使用 `--split-per-abi`：Flutter 的后者会给不同架构增加 `versionCode` 偏移，导致未来回到通用包时可能被 Android 判为降级。Gradle 同时按目标架构过滤依赖中的原生库；CI 检查每份 APK 的签名、版本代码与实际架构。

本地执行 `powershell -NoProfile -File scripts/build_signed_android.ps1`。脚本读取现有的本机签名配置，最终可分发文件在 `build/release/`，包括各 APK 的校验文件、AAB 和更新清单。构建依赖 Python 3.11+。`build/app/outputs/flutter-apk/app-release.apk` 会被各架构构建覆盖，**发布时使用 `build/release/` 中的文件**。

本地签名构建还会自动检查四份 APK 的包名、版本号、版本代码和固定签名证书。也可单独运行 `scripts/verify_signed_apks.ps1`，不匹配时直接报错。

原生安装入口保存在 `native_templates/android/app/src/main/kotlin/com/aetikyue/hormone/MainActivity.kt`。重建 Android 平台目录时，须连同 Manifest 与 `res/xml/filepaths.xml` 一并应用；发布流程和本地签名脚本均已包含这一步。

## 接入自有下载源

需要一个自己控制的 HTTPS 静态下载目录。URL 为公开信息，密钥只保存在发布环境中。未配置时无需存储账号，应用使用公共中转与 GitHub 回退。

注意：不能假定新建对象存储桶的默认域名支持 APK。[腾讯云 COS 的默认域名限制](https://cloud.tencent.com/document/product/436/102489)明确禁止部分新桶通过默认域名下载 APK。需要自定义域名时，应先核实服务商要求；不愿注册域名或备案时，可先使用下述公共中转方案。

目录示例：

```text
https://updates.example.com/hormone/
  latest.json
  vX.Y.Z/
    hormone-vX.Y.Z-android.apk
    hormone-vX.Y.Z-arm64-v8a.apk
    hormone-vX.Y.Z-armeabi-v7a.apk
    hormone-vX.Y.Z-x86_64.apk
    ...各 APK 的 .sha256 文件
```

`latest.json` 由 `scripts/prepare_update_manifest.py` 从构建后的实际文件生成，包含版本、更新日志、文件大小和 SHA-256，保留 GitHub 原始下载 URL 作为备用。必须先上传全部版本文件，再替换 `latest.json`；不要手工编造哈希或让未完成上传的版本成为最新版本。

### GitHub Actions 可选的 S3 兼容上传

在仓库 Settings → Secrets and variables → Actions 配置：

| 类型 | 名称 | 内容 |
|---|---|---|
| Variable | `HORMONE_UPDATE_BASE_URL` | 公开 HTTPS 下载目录，例如 `https://updates.example.com/hormone/` |
| Variable | `HORMONE_UPDATE_S3_URI` | 对应上传目录，例如 `s3://your-bucket/hormone` |
| Variable | `HORMONE_UPDATE_S3_ENDPOINT` | 服务商 S3 兼容接口地址；AWS S3 可留空 |
| Variable | `HORMONE_UPDATE_S3_REGION` | 服务商要求的 region；默认 `us-east-1` |
| Secret | `HORMONE_UPDATE_S3_ACCESS_KEY_ID` | 仅允许写入该发布目录的访问密钥 ID |
| Secret | `HORMONE_UPDATE_S3_SECRET_ACCESS_KEY` | 对应访问密钥 |

公开下载目录必须映射到该 S3 URI，且允许用户通过 HTTPS 读取文件。某些对象存储需要额外启用 S3 兼容接口；不支持该协议时，保留相同目录布局，使用服务商上传工具替换 workflow 的上传步骤。

只有设置 `HORMONE_UPDATE_BASE_URL` 才启用自动镜像上传。GitHub Release 发布完成后上传镜像；重建旧标签时，不覆盖新版本的 `latest.json`。上传失败会使发布任务报错；应用仍能回退到 GitHub。

带 CDN 时，让 `latest.json` 不缓存或每次重新验证，版本文件可长期缓存。已发布的版本文件应保持不变，修复请发新版本，以免客户端清单与缓存中的 APK 校验不一致。

本地构建注入同一地址：

```powershell
powershell -NoProfile -File scripts/build_signed_android.ps1 -UpdateBaseUrl 'https://updates.example.com/hormone/'
```

以上域名只是示例，不是已部署服务。首次启用本功能需要先把含新更新器的版本送到用户设备，之后的更新才会自动选择小包与镜像。旧版本仍按原逻辑下载通用包。

## 不注册域名的过渡方案：公共下载中转

当前选择 [GHFast](https://ghfast.top/) 中转公开的 GitHub Release APK。无需新建存储账号、域名或修改 DNS。它是第三方公共服务，没有为本项目承诺可用性；限速、缓存和网络变化都可能影响效果。服务商可以看到客户端 IP 和公开下载路径。

只把本仓库的公开 APK URL 交给中转，带凭据、查询参数、其他仓库或其他域名的地址不会被转发。版本、文件大小和 SHA-256 仍由 GitHub 提供；启用自有镜像时沿用自有镜像的信任边界。不能把公共中转地址填入 `HORMONE_UPDATE_BASE_URL`，后者需要包含 `latest.json` 的自有目录。

仓库 Actions Variable `HORMONE_GITHUB_PROXY_URL` 可替换中转 HTTPS 前缀，未设置时使用 `https://ghfast.top/`，设为 `off` 关闭公共中转。它与 S3 上传无关，不会触发云存储上传。配置在构建时生效；已安装版本不会因仓库变量变化而自动换线路，用户可随时在更新弹窗选择“GitHub 直连”。

本地签名构建默认启用同一线路；关闭方式：

```powershell
powershell -NoProfile -File scripts/build_signed_android.ps1 -GitHubProxyUrl off
```

2026-09-12，本机对 v1.2.5 ARM64 APK 连续做三轮 4 MiB 样本对比（包含连接开销，交替请求顺序）：

| 线路 | 第 1 轮 | 第 2 轮 | 第 3 轮 |
|---|---|---|---|
| GitHub | 7.047 秒 | 7.828 秒 | 连接失败，10.000 秒 |
| GHFast | 2.828 秒 | 2.797 秒 | 2.687 秒 |

两轮均成功的对比中，GHFast 样本耗时约为直连的 36%～40%。之后单独读取完整文件，30,569,891 字节用时 5.750 秒，SHA-256 为 `7f3e1bebe8f8c77d7bdf12e844a8f0dca96eaef2141937bfe7855af28fa1e2de`，与已发布 APK 一致。该结果仅代表测试时本机的实际网络路径，未证明全国运营商都能达到此速度；已有缓存也可能影响结果。

复测任意候选线路：

```powershell
python scripts/benchmark_update_download.py --github-url 'https://github.com/Aetik-yue/hormone/releases/download/v1.2.5/hormone-v1.2.5-arm64-v8a.apk' --mirror-url 'https://ghfast.top/https://github.com/Aetik-yue/hormone/releases/download/v1.2.5/hormone-v1.2.5-arm64-v8a.apk' --rounds 3 --seconds 15 --sample-mib 4
```

工具只在内存中读取限量样本，不安装或保存 APK；`sample_complete` 仅表示样本读完，不能代替整包校验。时间限制在连接和每次读取时检查，单次阻塞读取可能使总耗时超过指定秒数。正式接入前仍需整包校验和目标手机网络验证。

公共中转与手动直连从 v1.2.6 起提供。

## 验证

```text
dart run build_runner build --delete-conflicting-outputs
flutter analyze --fatal-infos --fatal-warnings
flutter test
python -m unittest discover -s scripts -p "test_*.py"
```

发布前在 Android 上验证：首次授权后安装、已有授权时安装、取消下载、断网后的回退，以及从旧版本覆盖升级。自动测试覆盖下载与校验逻辑，不能代替系统安装器的实机确认。


## 触发正式发布

保留原来的 `vX.Y.Z` 标签发布方式。若希望在构建通过后才创建标签，可以在准备好版本号与更新日志、完成本地检查后，将提交信息恰好为 `chore(release): publish vX.Y.Z` 的提交推送到 `main`。请把 X.Y.Z 替换为实际版本号。两种方式任选一种。

发布任务检查版本、测试、签名、包名和架构。使用发布提交时，任务还会确认该提交仍是 main 的最新提交，且同名标签不存在，再以本次构建的提交创建标签和 Release。上传后逐个核对文件大小与 SHA-256。重建已有标签时使用 Actions 中的 Release Build 手动入口。
