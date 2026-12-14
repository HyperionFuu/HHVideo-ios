# HH短剧（iOS）

一个**纯播放器外壳**：不内置、不存储、不分发任何内容，内容完全由你自己配置的源提供。

- SwiftUI + AVFoundation（AVPlayer）· iOS 16+
- 横竖屏自适应，全屏、滑动快进、亮度手势、倍速、自动连播、断点续播
- 内容源可配置：接口地址、请求头、各接口路径、返回字段路径全在 JSON 里，换源不用重装

## 构建

远端（推荐）：推到 GitHub，`Actions → build-unsigned-ipa` 自动出未签名 IPA，产物在 artifact 里。

本地（需要 macOS + Xcode）：

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project HHVideo.xcodeproj -scheme HHVideo \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
bash scripts/package-ipa.sh
```

## 配置源

App 内路径：`设置 → 编辑源配置（JSON）`，粘贴后保存即生效；也可以从文件导入，配置只存在本机。

`source.example.json` 是模板，字段含义：

| 字段 | 说明 |
| --- | --- |
| `name` | 源的名字，随便写 |
| `baseURL` | 接口根地址，下面所有相对路径都拼在它后面 |
| `headers` | 附加请求头，例如鉴权 token |
| `playbackMethod` | 取播放地址用 `GET` 还是 `POST`（POST 会带一个 `{}` 的 body） |
| `endpoints.categories` | 分类列表，留空则不显示分类栏 |
| `endpoints.list` | 首页列表 |
| `endpoints.categoryList` | 按分类取列表，留空则回落到 `list` |
| `endpoints.search` | 搜索 |
| `endpoints.detail` | 详情（含分集），留空则按 `episodeCount` 自动生成 1..N 集 |
| `endpoints.playback` | 取某一集的播放地址 |
| `map.*` | 上面每个接口返回 JSON 里字段的位置，点号分隔，数组下标写数字 |

路径模板里的占位符：

- `{page}` `{size}` 分页
- `{category}` 分类 id
- `{query}` 搜索词
- `{id}` 内容 id
- `{episode}` 集号（从 1 开始）
- `{episodeId}` 分集接口返回的原始 id

字段映射示例：列表返回 `{"data":{"items":[...]}}`，`map.listPath` 就写 `data.items`；播放接口返回 `{"data":{"playUrl":"..."}}`，`map.playbackURLPath` 就写 `data.playUrl`。

## 手势

| 操作 | 效果 |
| --- | --- |
| 单击 | 显示 / 隐藏控制栏 |
| 双击 | 播放 / 暂停 |
| 左右滑 | 快进快退（带时间气泡） |
| 上下滑 | 调亮度 |
| 底部进度条拖动 | 精确跳转 |

## 许可

仅供个人学习与技术研究，内容合规责任由使用者自负。