# 红果迷 Android 原生端

本项目基于 [OOIUa/hongguo-android](https://github.com/OOIUa/hongguo-android) 的 Kotlin / Compose / Media3 原生客户端改造，包名统一为 `com.hongguomi.ajun`。

## 与 Rust Core 的接入

- `app/src/main/jniLibs/{arm64-v8a,armeabi-v7a}/liblvguo_core.so`：统一核心动态库。
- `app/src/main/java/ink/pengfei/lvguo/core/CoreBridge.java`：JNI 桥接（包名与类名不可改）。
- `app/src/main/java/com/hongguomi/ajun/core/LvguoCoreHost.kt`：Core 初始化与 Action 调用封装。
- `DramaRepository` 的推荐流、搜索、详情、播放已优先调用 Core：
  - `foryou` → 首页推荐
  - `search` → 搜索
  - `detail` → 详情与剧集列表
  - `play` → 返回本地 CENC 解密流 URL，交给 Media3 播放
- Core 初始化失败或某次调用失败时，自动回退原 Java 协议层，保证可用性；后续验证完成后可移除旧层。

## 构建

```bash
./gradlew :app:assembleDebug
./gradlew :app:assembleRelease -PappVersionCode=10027 -PappVersionName=4.0.2-native
```

`local.properties` 需配置 Android SDK 路径。
