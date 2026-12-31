# 车辆模型管理器 0.1.0

本地实验包，面向 INFOZ Model Y 2026.26.200.11。通过 PlaidBox 导入 dist 下的签名包，需 L4 授权。安装和预览不会自动修改引擎。

1. 挂 P 挡并确认底部运行引擎。档位未知、固件不符、发现外部挂载时不要继续。
2. 顶部 Godot 和 Unreal 只切换图库。首次建议保留原厂模型，用底部按钮切换引擎，等待服务和心跳稳定。切换可能短暂中断行车可视化。
3. 检查原厂画面后再选择对应引擎的模型，点击应用。Godot 替换 Bayberry 资源，老款 Y 可能仍显示原车。Unreal 仅在日志识别 Bayberry 时尝试 Roadster，重新加载后需看到 Poppyseed。图片为作者预览。
4. 更换模型或引擎前先恢复原厂模型。卸载前恢复原厂模型，再切回最初的 Godot。临时挂载不会改写原厂资源，引擎开关单独保存，可能跨重启保留。
5. 失败时等待回退完成，必要时选择恢复原厂模型或恢复之前的引擎。若恢复失败或行车画面异常，请保持驻车，查看 /run/clyde-models/job.log 和 /run/clyde-models/msg。心跳仅代表服务状态，不能验证渲染正确。

资源来自 [ARC10](https://github.com/981773252/tesla-usb-root-mark-panel/releases/tag/v1.0.9) 和 [Roadster Mod](https://github.com/bzmaii/roadster-mod)。本地测试使用，公开分发前需确认资源授权。

已包含处理好的资源。prepare.py 仅在重新处理原始 arc.tgz 时使用。Linux 下运行 python3 test.py 验证模拟切换和合并，界面测试需要 Edge 和 playwright-core。

## 构建

Linux x86_64，Go 1.24.6、GCC、Python 3。

```sh
bash build.sh
python3 "$PLAIDBOX_SDK/sdk.py" pack clyde.models -o dist --sign-key "$PLAIDBOX_KEY"
```

SDK 与签名密钥使用外部路径，密钥请保存在仓库外。
