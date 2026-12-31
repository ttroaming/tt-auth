<img src="Icon/preview.png" width="128" alt="tt Auth 图标">

# tt Auth

原生 macOS 两步验证（TOTP）验证器，使用 SwiftUI 和 Liquid Glass 界面。

- 导入 Google Authenticator 的导出二维码，可一次拖入多张图片
- 支持标准 `otpauth://` 二维码、粘贴二维码和手动输入密钥
- 点击卡片复制验证码
- 密钥只保存在 macOS 钥匙串，App 在沙盒中运行，没有联网权限
- 没有云备份，请在手机上保留一份验证码

不支持 HOTP（按次数变化的验证码）。本项目与 Google 无关。

## 编译和安装

需要 Apple 芯片的 Mac、macOS 26 或更高版本，以及安装在 `/Applications` 的 Xcode。

```bash
./build.sh     # 编译并运行测试
./install.sh   # 装进“应用程序”，并在桌面创建快捷方式
```

App 使用本地临时签名。重新编译后，macOS 可能会再次询问是否允许访问钥匙串。

用假账号预览界面：

```bash
open -n "tt Auth.app" --args --demo
```

## 目录

- `Sources/`：验证码核心、钥匙串存储和界面
- `Tests/`：RFC 6238 标准测试和二维码导入测试
- `Icon/`：图标和绘制代码
