/// Per-Monitor V2 DPI 感知 + Windows 10/11 兼容性声明（tao 的事件循环也会调用
/// SetProcessDpiAwarenessContext，这里通过 manifest 在进程启动前生效，避免首帧模糊/缩放错位）。
/// 注意：manifest 必须是纯 ASCII（rc.exe 可能按本地代码页写入中文导致 XML 解析失败）。
#[cfg(target_os = "windows")]
const PC_MANIFEST: &str = r#"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
  <assemblyIdentity type="win32" name="ink.pengfei.lvguo.pc" version="0.0.0.0" processorArchitecture="*"/>
  <description>LvguoPC</description>
  <compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1">
    <application>
      <supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/>
      <supportedOS Id="{1f676c76-80e1-4239-95bb-83d0f6d0da78}"/>
      <supportedOS Id="{4a2f28e3-53b9-4441-ba9c-d69d4a4a6e38}"/>
      <supportedOS Id="{35138b9a-5d96-4fbd-8e2d-a2440225f93a}"/>
      <supportedOS Id="{e2011457-1546-43c5-a5fe-008deee3d3f0}"/>
    </application>
  </compatibility>
  <application xmlns="urn:schemas-microsoft-com:asm.v3">
    <windowsSettings>
      <dpiAware xmlns="http://schemas.microsoft.com/SMI/2005/WindowsSettings">true/pm</dpiAware>
      <dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2, PerMonitor</dpiAwareness>
    </windowsSettings>
  </application>
</assembly>
"#;

fn main() {
    #[cfg(target_os = "windows")]
    {
        let mut res = winresource::WindowsResource::new();
        let icon = "../../packaging/windows/app_icon.ico";
        if std::path::Path::new(icon).is_file() {
            res.set_icon(icon);
        }
        res.set_manifest(PC_MANIFEST);
        res.set("ProductName", "绿果PC");
        res.set("FileDescription", "绿果PC 桌面客户端");
        if let Err(e) = res.compile() {
            eprintln!("cargo:warning=嵌入 Windows 图标失败: {e}");
        }
    }
}
