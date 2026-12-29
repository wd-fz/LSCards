# LSCards 阵营模组

在 **模组工坊 → 下载模组** 选择中国或日本。下载完成后点「启用」，也可以稍后在「我的模组」中启用。已保存的模组可以离线使用。

| 模组 | 文件 | 可组牌 | 预组 | 总部 |
| --- | --- | ---: | ---: | --- |
| 中国 CN | [china.kpack](china.kpack) | 130 | 3 | 南京 |
| 日本 JP | [japan.kpack](japan.kpack) | 47 | 2 | 东京 |
| 中国与日本 | [deepshawn.kpack](deepshawn.kpack) | 177 | 5 | 南京、东京 |

一次只能启用一个模组。两国同场时，网页版可开启工坊的「中国与日本」，其他客户端请手动导入合包。联机双方须使用相同的牌库。

这些文件由 [DeepShawn 的源数据](deepshawn/)生成。更新单国包时，同步更新[下载目录](../lib/state/mod_download.dart)中的文件长度、SHA-256、牌数和仓库备用地址，确保后备版本已经包含相同文件。运行 `flutter test test/widgets/mod_download_test.dart` 核对两份原件。
