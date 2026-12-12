# Audio 模块

一句话调用，零耦合。别的模块/脚本不需要 Kernel、不需要节点引用、不需要判空。

```gdscript
AudioMgr.play_sfx("ui_click")
AudioMgr.play_music("town_day")
```

## 资源放哪

`Assets/Resources/Audio/` 或 `user://audio/`（后者可热更）。同名 `.ogg` / `.mp3` / `.wav` 自动找，不写扩展名也行。
也可以直接传 `res://` / `user://` 完整路径。

## 格式：Web 小游戏用什么

| 用途 | 推荐格式 | 理由 |
| --- | --- | --- |
| 音效 | **.ogg (Vorbis)** | 体积小、解码开销低，Godot 全平台通吃；短音效也可用 .wav 零解码延迟 |
| 音乐 | **.ogg (Vorbis)** | 同码率下比 mp3 体积更小、无专利费；长循环用低码率（64–96 kbps）足够 |
| 语音 | **.ogg** 或 **.mp3** | 都是"低音质但占用极低"；mp3 兼容性最好，ogg 体积更小 |
| 视频 | **.ogv (Theora)** 桌面通用；**.mp4 (H.264)** 只有抖音运行时能播 | Godot 核心不带 H.264 解码器，mp4 靠抖音的 TTVideoStream 原生类 |

**结论**：低音质、极小体积的就是 **Ogg Vorbis（.ogg）**——开源、免版税、同码率比 mp3 更小。
Web 端不要用 .wav 做长音乐（体积是 ogg 的 10 倍以上）。

## 三种播放

```gdscript
# 1. 平面音效（UI、菜单）——多个同时响
var h := AudioMgr.play_sfx("hit", {"volume_db": -3.0, "pitch": 1.1})

# 2. 3D 音效——距离近响、距离远轻，左右声像自动算
AudioMgr.set_listener(hero.global_position)              # 听者 = 主角（世界像素坐标）
AudioMgr.play_sfx_3d("footstep", Vector2(1200, 800))     # 300px 内满音量，2000px 外听不到
AudioMgr.follow_listener(hero)                           # 也可以让听者自动跟随

# 3. 音乐 / 语音 / 视频——各自独占通道
AudioMgr.play_music("town_day")        # 默认循环 + 淡入；同 id 不重播
AudioMgr.play_voice("npc_hello")       # 单通道，新的顶掉旧的
AudioMgr.play_video("intro", {"on_finished": _on_done})   # 全屏覆盖层
```

## 暂停 / 继续 / 停止

```gdscript
# 音效（平面、3D 都行）
AudioMgr.pause(h)
AudioMgr.resume(h)
AudioMgr.stop(h)

# 音乐 / 语音 / 视频
AudioMgr.pause_music()
AudioMgr.resume_music()
AudioMgr.pause_voice()
AudioMgr.resume_voice()
AudioMgr.pause_video()
AudioMgr.resume_video()

# 一把全暂停（游戏暂停、看广告、切后台）
AudioMgr.pause_all()
AudioMgr.resume_all()
```

暂停会把播放位置记下来，继续时从原处接着放。

## 音量与静音

```gdscript
AudioMgr.set_volume("music", 0.6)   # 0~1；kind: master/music/sfx/voice/video
AudioMgr.set_mute("sfx", true)
AudioMgr.toggle_mute("music")
```

四条总线（Music / SFX / Voice / Video）挂在 Master 下，调一条不影响别的。

## 常用参数

`play_sfx` / `play_sfx_3d` 的 `options`：

| 键 | 作用 |
| --- | --- |
| `volume_db` | 音量（dB，0 为原始） |
| `pitch` | 音高倍率，1.0 原速 |
| `loop` | 循环 |
| `channel` | 同 channel 的新音效顶掉旧的（脚步声、连续攻击） |
| `on_finished` | Callable，播完回调 |
| `unit_size` | （3D）多近开始衰减，默认 300px |
| `max_distance` | （3D）多远听不到，默认 2000px |
| `attenuation` | （3D）`inverse` / `inverse_square` / `logarithmic` / `none` |
| `panning_strength` | （3D）左右声像强度 0~1，默认 0.6 |

## 装载

模块 id `audio`，已在 `modules.json` 启用，零依赖。模块没装载时 `AudioMgr` 走空执行块：
同样的方法集、全部无效返回，调用点不用改。

## 注意

- 混音总线在运行时用 `AudioServer.add_bus()` 建，不进 `default_bus_layout.tres`，所以删掉模块目录也不影响其余。
- 3D 音效用 `AudioStreamPlayer3D` + `AudioListener3D`，不要求存在 3D 世界或 Camera3D；2D 像素坐标直接当 3D 的 xy 用，z 恒 0。
- 无头（headless）运行没有真实音频输出，`player.playing` 的回读不可靠，所以播放状态由模块自己记账。
