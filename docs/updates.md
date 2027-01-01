# 发布 V2 更新

V2 从 `v2-main` 的 [updates/v2.xml](../updates/v2.xml) 读取签名清单，安装包放在 GitHub Releases。V1 不使用这份清单。初始清单没有可更新的版本。

1. 在 TypingPractice 目标里递增 `CURRENT_PROJECT_VERSION`，再设置 `MARKETING_VERSION`。Sparkle 用前者判断新旧。V2 beta1 的构建号为 3，V2 beta2 为 4。
2. 在发布用的 Mac 上运行 `scripts/prepare-update.sh V2beta2`，把参数换成本次发布的 GitHub 标签。脚本在 DerivedData 下生成通用 DMG 和签名清单，不上传文件。
3. 将 DMG 以原文件名上传至对应标签的 GitHub Release。发布后确认无需登录就能下载。不要重新打包或替换同一版本的 DMG。
4. 用脚本输出的 `v2.xml` 原样替换 `updates/v2.xml`，提交到 `v2-main`。从上一版打开「检查更新…」，验证下载、安装、重启和版本号。

签名密钥保存在发布用 Mac 的登录钥匙串里，账户为 `BOSSDAI.TypingPractice`。请安全备份并保密。仓库只保存公钥。修改清单或安装包后必须重新签名。

本地签名没有 Apple 团队 ID，加载 Sparkle 需要动态库验证例外。Xcode 把本地签名标识 `-` 转为标识符 `_`，因此 `LOCAL_SIGNING__` 只匹配本地签名。使用 Developer ID 签名时保持动态库验证开启。两种签名都保留应用沙盒，并在解包前验证更新签名。
