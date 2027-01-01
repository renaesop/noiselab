<p align="center"><img src="docs/icon.png" width="100" alt="NoiseLab 波形图标"></p>
<h1 align="center">NoiseLab · 噪声实验室</h1>
<p align="center"><strong>夜深了，到底是哪台机器还在嗡嗡响？</strong></p>
<p align="center">把 iPhone 放在桌上，看看那一声「嗡」落在哪个频率。</p>
<p align="center">
<a href="https://github.com/renaesop/noiselab/actions/workflows/ios.yml"><img src="https://github.com/renaesop/noiselab/actions/workflows/ios.yml/badge.svg" alt="iOS 构建状态"></a>
<img src="https://img.shields.io/badge/iOS-17%2B-14191b?logo=apple" alt="iOS 17+">
<img src="https://img.shields.io/badge/SwiftUI-Liquid%20Glass-c2fb57?labelColor=191d1c" alt="SwiftUI">
</p>
<p align="center"><b>免费 · 无广告 · 无内购 · 不留录音</b></p>
<p align="center"><a href="https://apps.apple.com/app/id6852619992"><strong>在 App Store 查看 NoiseLab 1.1</strong></a> · <a href="docs/launch/hum-zh.png">中文演示图</a> · <a href="docs/launch/hum-en.png">English preview</a><br><sub>iPhone · iOS 17 及以上 · 中国大陆区暂未提供</sub></p>
<p align="center"><a href="https://renaesop.github.io/noiselab/?lang=zh-Hans">简体中文</a> · <a href="https://renaesop.github.io/noiselab/zh-Hant/">繁體中文</a> · <a href="https://renaesop.github.io/noiselab/en/">English</a> · <a href="https://renaesop.github.io/noiselab/ja/">日本語</a></p>

<p align="center">
<img width="31%" src="fastlane/screenshots/zh-Hans/medium-01-level.png" alt="模拟声级仪表">
<img width="31%" src="fastlane/screenshots/zh-Hans/medium-02-composition.png" alt="频谱和频段能量">
<img width="31%" src="fastlane/screenshots/zh-Hans/medium-03-experiment.png" alt="无声干涉实验">
</p>
<p align="center"><sub>1.1 版 iPhone 模拟器实拍 · 内置无声演示 · 图中变化仅代表虚拟声场</sub></p>

## 声音指南 · Field guides

[简体中文](https://renaesop.github.io/noiselab/guides/) · [繁體中文](https://renaesop.github.io/noiselab/zh-Hant/guides/) · [English](https://renaesop.github.io/noiselab/en/guides/) · [日本語](https://renaesop.github.io/noiselab/ja/guides/)

[20 到 80 分贝的区别](https://renaesop.github.io/noiselab/guides/decibel-examples/) · [敲击前后 dBFS 算例](https://renaesop.github.io/noiselab/guides/negative-dbfs/) · [手机分贝仪的精度](https://renaesop.github.io/noiselab/guides/sound-meter-accuracy/) · [单点干涉实验](https://renaesop.github.io/noiselab/guides/speaker-interference/)

**关上窗，能安静多少？** [在线测分贝](https://renaesop.github.io/noiselab/tools/decibel-meter/) · [Online decibel meter](https://renaesop.github.io/noiselab/en/tools/decibel-meter/)

先试试关窗、开窗和敲击的无声演示，再用麦克风比较。网页用未加权的 dBFS 粗估分贝，和 App 默认的 dB(A) 读数不能直接比较。

**晚上，咖啡馆和街边哪里更吵？** [试用个人噪音地图](https://renaesop.github.io/noiselab/tools/noise-map/) · [Explore the noise map](https://renaesop.github.io/noiselab/en/tools/noise-map/)

在四个虚拟地点之间切换，查看早晚的声级、天气和低中高频占比。演示无需定位或麦克风。

**房间里一直嗡嗡响？** [打开在线频谱分析仪](https://renaesop.github.io/noiselab/tools/spectrum-analyzer/) · [Try the audio spectrum analyzer](https://renaesop.github.io/noiselab/en/tools/spectrum-analyzer/)

先关掉网页上的模拟风扇，观察 180 Hz 的峰。也可以主动打开麦克风，测一分钟身边的声音。分析只在浏览器内进行，不保存、不上传音频。

**两台风扇各 60 dB，一起开有多响？** [试试分贝叠加计算器](https://renaesop.github.io/noiselab/tools/decibel-calculator/) · [Try the dB calculator](https://renaesop.github.io/noiselab/en/tools/decibel-calculator/)

## 一分钟，找出房间里的低频声

1. **放稳手机，点「开始实测」。** 看一眼主频。比如，房间里一直有一根 180 Hz 的尖峰。
2. **切到「构成」，拖动频谱。** 看低、中、高频各占多少能量。声源识别给出可能的线索。
3. **保持位置不变，每次关掉一件电器。** 如果关掉风扇时尖峰消失，再打开它又回来，你就找到了值得排查的对象。

首次打开是无声模拟，不需要麦克风权限。进入「实验」就能看虚拟扬声器怎样改变一支 180 Hz 的纯音。

## 敲了一下桌面，刚才有多响？

点「开始实测」，让手机先听一秒周围的声音，再轻敲一下。中央数字显示当前环境声级。声音回落后，表盘还能短暂显示「刚才升高了多少」。比如从 40 到 70 dB(A)，升幅就是 30 dB。声音强弱可以参考[常见环境声级](https://www.nps.gov/subjects/sound/understandingsound.htm)。

未校准时，仪表、历史和热点都采用同一个[通用起始偏移量](https://earlimit.whtsky.me/support/)（A 计权或未计权的数字电平加 120 dB）。这项假设未经逐机验证，读数可能与实际声压级相差较大。很安静时，麦克风自身的底噪也会影响结果。显示「≈20」不能证明房间的声级恰好是 20 dB(A)。

右上角的「测量设置」可切换到原始 dBFS。要做[参考校准](https://www.faberacoustical.com/help_x/soundmeter_x/help_x_11/tutorials/builtinmic.html)，在实测时用放在手机旁的声级计测量稳定的 1 kHz 参考声，输入未计权读数。应用会用最近 3 秒的能量平均值计算本次偏移量，取代通用值。保存时保留原始功率和本次参考校准信息，旧记录无需改写。

## 哪个位置更吵？试试 1.1 的个人噪音地图

<p align="center">
<img width="34%" src="fastlane/screenshots/zh-Hans/medium-04-history.png" alt="按测量时间查看声级和低中高频能量">
<img width="34%" src="fastlane/screenshots/zh-Hans/medium-05-hotspots.png" alt="按网格汇总个人测量的噪音地图">
</p>
<p align="center"><sub>四条模拟记录，三个区域。点开地图标记可以查看该区域的历次测量。</sub></p>

早高峰的路口和公园深处，哪边的低频更强？用同一台手机，在两个地方各测一分钟，再打开「历史」对照。地图按区域汇总，家里不同房间很可能落在同一格。

1. 在「历史」展开保存设置。**地点和 iCloud 默认关闭**，按需开启「关联地点和天气」与「新记录存入 iCloud 云盘」。
2. 在固定地点开始实测，点「停止并保存」。每条记录包含时间、时长、声级、频带能量和常见声源线索。只在手动保存时请求一次定位。位置按约 0.001°、0.01° 或 0.1° 的网格取整，定位越粗，网格越大。
3. 打开「噪音热点」。选择 7 天、30 天或全部时间。地图和列表只汇总自己的记录。点开一个区域，再选一条测量，能看到对应小时的气温、风速、降水量和湿度。天气由 Apple WeatherKit 在查看详情时查询，需要网络。
4. 默认在本机保存。iCloud 云盘不可用时会尝试写回本机。可以把本机记录逐条移入 iCloud，也可以在详情中删除。关闭开关会隐藏云端记录，从 iCloud 删除则会同步到使用同一账户的其他设备。

热点按有效时长合并线性声能，再换算为分贝。校准和未校准的数据分别排名，频段比例按未计权能量计算。声源线索按分类器检出次数排序。保存位置代表停止时所在区域，适合固定测点。地图颜色只用于比较个人记录，不能用于判定安全或合规。

**1.0 与 1.1 的差别**　1.0 的统计仅保留在当前会话。地点、历史、地图、天气和 iCloud 是 1.1 新增的可选功能。

## 读懂这三个数

| 读数 | 它能告诉你什么 |
| --- | --- |
| 声级 | 默认显示 A 计权的环境声级。带「≈」的整数为未校准粗估值。实测时若声音突增至少 6 dB，青色刻度会标出最近 2 秒内升幅最大时的读数。 |
| 频带能量 | 20–250 Hz、250 Hz–2 kHz、2–20 kHz 的未计权能量分布。声源旁的百分比则是模型置信度。 |
| 目标音变化 | 干涉前后，指定频率在麦克风位置的电平差。负值表示这个位置的目标音变弱。 |

## 手机能靠扬声器抵消噪声吗？

可以试一次很小的实验。把 iPhone 放在桌上，远离耳朵，调低媒体音量，等待稳定的 100–450 Hz 主音。确认后，App 会测量基线，发出短探测音，估计扬声器到麦克风之间的振幅和相位变化，再根据剩余信号调节输出。结束前，App 会先停声，再测一次环境音。如果前后基线明显不同，就撤回本次降幅读数。

实测时，点「查看启动条件」可以看到当前缺少的条件。比如，普通谈话很难锁定主音。只想体验流程时，点「切换输入」选择「使用模拟信号（不发声）」，再点「运行无声模拟」。

- 单次最长 8 秒。移动手机、切走页面、输入过强或目标音持续增响会中止实验。
- 只适合稳定的单一音调。其他位置可能更响，请勿贴耳操作。人声、突发声和整个房间的降噪都超出这个实验的能力。
- 模拟信号不会驱动扬声器。虚拟声场的读数不能预测手机实测效果。
- 没有参考仪器时，请比较同一设备、同一位置的变化。不要用估算值作安全或合规判定。

## 在本地运行

界面、权限说明、实验提示和声源名称都会跟随系统语言，支持简体中文、繁体中文、英文和日文。每次构建都会读取 Apple 声音分类器的类别列表，逐项检查翻译，再核对 iPhone 和模拟器安装包里的语言资源。

用 Xcode 26 或更新版本打开 [NoiseLab.xcodeproj](NoiseLab.xcodeproj)，选择 NoiseLab 方案。模拟器可直接运行演示。真机选择自己的签名团队。使用自己的 App ID 时，需要启用 WeatherKit 及其 App Service 和 iCloud Documents，并将项目授权文件与 HistoryFiles 中的容器标识同步改为自己的容器。最低系统为 iOS 17，较新系统使用原生 Liquid Glass 控件。

```sh
git clone https://github.com/renaesop/noiselab.git
cd noiselab
Scripts/check.sh
open NoiseLab.xcodeproj
```

Mac 上还可以执行 `Scripts/mac.sh` 和 `open .build/NoiseLab.app` 体验界面与麦克风分析。本地 Mac 体验版只提供无声干涉模拟，没有 iCloud 与 WeatherKit 发布授权，适合验证本机记录和界面。

## 信号从哪里来

- **AVAudioEngine → Accelerate**　读取实际采样率，使用 8192 点 Hann 窗和 50% 重叠 FFT。频谱按对数频率聚合为 84 个频带。声级先对功率做时间平均，再转成分贝。
- **Sound Analysis → 可能的声源**　Apple 内置分类器在设备上推断。分类与频谱走独立队列，声音不会上传。系统会把相互重叠的几秒声音一起分类。干涉实验后，只有整段分析窗口都避开实验和停声后的缓冲时间，声源线索才会重新计入历史和热点。
- **Core Motion → 移动提示**　加速度和旋转速率辅助判断手机是否稳定。
- **相位跟踪 → 单频控制**　根据相邻帧相位估计频率，复数解调得到目标音幅相。渲染器独立限幅，超过 400 ms 没有控制更新就静音，迟到的指令不能重新发声。另按音频采样数独立限制单次最长 8 秒。

[算法自检](Tests/Checks.swift)覆盖已知信号、校准、模拟声路、异常退出和输出保护。[回路测试](Tests/AcousticLoop.swift)将扬声器渲染的 PCM 延迟 10–100 毫秒后送回分析器，检验声源变化与控制中断。[GitHub Actions](.github/workflows/ios.yml) 自动运行这些检查，编译 iPhone 和模拟器版本，在模拟器中逐一启动四种语言的五个页面，同时在独立的全新模拟器上用 [XCUITest](NoiseLabUITests/NoiseLabUITests.swift) 验证页面交互和无声实验。

[下载 1.1 模拟器预览版](https://github.com/renaesop/noiselab/releases/tag/v1.1.0-preview.2)，解压后把 NoiseLab.app 拖到运行中的 iPhone 模拟器。运行下面的命令可以直接用四条虚拟记录预览热点。结束后从主屏幕正常启动，就能回到自己的记录。

```sh
xcrun simctl launch --terminate-running-process booted io.github.renaesop.noiselab -DemoPage hotspots
```

实际天气查询、iCloud 跨设备同步和扬声器干涉需要在具备相应权限的 iPhone 上验证。GitHub Actions 中的 **NoiseLab-Unsigned-Archive** 是未签名的设备归档，无法直接安装。

[帮助与支持](https://renaesop.github.io/noiselab/) · [隐私政策](https://renaesop.github.io/noiselab/privacy/) · [反馈问题](https://github.com/renaesop/noiselab/issues)

## 上架前验证

请按[真机清单](Tests/DeviceChecklist.md)测试扬声器、运动检测和系统打断。模拟器没有真实声路，无法确认物理干涉效果。

[商店文案](fastlane/metadata)和[截图](fastlane/screenshots)按语言整理。在已登录开发者账号的完整 Xcode 环境中，设置签名团队环境变量 `TEAM_ID`，执行 `Scripts/distribute.sh --export` 导出本地签名包。显式使用 `--upload` 时才上传到 App Store Connect。

[App Store upload](.github/workflows/app-store.yml) 只接受仓库所有者从 `main` 手动发起的发布。签名和上传分别使用 `app-store` 环境中的凭据。流程会校验签名、应用标识、构建号和安装包内的语言资源，上传后还要在 App Store Connect 选择构建并提交审核。日常 CI 和拉取请求不使用发布凭据。

仓库所有者可在已用 `gh` 登录的本机执行 `node Scripts/app-store-status.mjs`，查看最近四个 iOS 版本的审核状态和最近四次构建的处理状态。这个[只读工作流](.github/workflows/app-store-status.yml)仅向 Apple 请求 NoiseLab 的版本和构建列表。临时令牌限定为两项读取操作，日志里的回复经加密，仅发起查询的本机进程能解密。查询不会上传新构建或更改提审状态。
