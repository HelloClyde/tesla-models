# 车模库 0.3.0

适用于 INFOZ Model Y 2026.26.200.11 的 PlaidBox L4 实验应用。[软件下载](https://raw.githubusercontent.com/HelloClyde/plaidbox-apps/main/pkgs/clyde.models-0.3.0.tpkg.tar.gz) · [独立模型包](https://github.com/HelloClyde/plaidbox-apps/tree/main/models/clyde.models) · [PlaidBox 应用源](https://raw.githubusercontent.com/HelloClyde/plaidbox-apps/main/index.json)

## 软件和模型分开下载

安装包提供车模管理、46 张本地图片和两款互动预览。打开、浏览、预览均无需联网。16 款实车模型分开下载。只有点击「下载模型」时才会联网，完成后由你单独确认「应用模型」。下载、取消或删除均不会切换引擎或重载画面。

单款下载大小可在车模名称旁查看。苏-27 约 7.0 MB，堡垒 317 约 5.3 MB，Roadster 的两个 PAK 合为一份约 10.4 MB 的下载。全部 16 款合计约 28.9 MB。模型内容与 0.2.1 相同，实车反馈已确认 0.2.1 的苏-27 在系统主界面显示正常。新版下载流程已在本地测试，待实车确认。

下载器只接受签名应用中登记的模型 ID，通过 HTTPS 访问应用源的固定路径。文件长度和 SHA-256 验证通过后才会替换本地副本。应用前再次核对实际读取的内容。应用更新后，持久化目录里校验通过的模型可以继续离线使用。模型清单和哈希随签名软件更新，软件升级不会批量下载模型。

缓存位于 /opt/games/var/WebApp.clyde.models/models/。已下载的车模在缩略图上标有勾。选中后可点垃圾桶按钮单独删除，保留图库和预览。使用中的模型须先恢复原厂。下载失败可重试，详情见 /run/clyde-models/transfer.log。

## 0.2.1 更新

修复系统主界面苏-27 过亮、偏小的问题。机身、坦克和三套改装的自制部件使用独立材质，限制强光下的高光亮度。保留座舱透明度、机身编号、履带顶点色、灯光和尾焰。应用内 3D 预览和原厂场景的灯光、摄像机、标记均未改动。

飞机和坦克在收起状态下按原车前后端点等比缩放，长度约 4.75 米。翼展和履带外侧宽于原车，不能用模型轮廓判断车距。升级不会替换正在显示的旧版模型。请在 P 挡先恢复原厂，完成更新后再应用新款。

## 使用

1. 在 PlaidBox 刷新 HelloClyde Apps，选择「车模库」0.3.0。已有旧版临时模型时先恢复原厂。若旧版无法恢复，可先升级同一应用，再用「恢复原厂模型」。不要在挂载未解除时卸载。旧版内置文件不会自动加入新缓存，首次使用只下载所选款式。
2. 挂 P 挡，确认底部显示的实际运行引擎。在「Model Y」中选款。苏-27、堡垒可点「3D 预览」手动开舱、开灯、刹车或播放演示。预览为本地模拟动画。无法使用 WebGL 时可查看三个角度的图片。
3. 点「下载模型」并等待出现「已下载」。五款 Model Y 模型使用 Godot。若当前为 Unreal，请单独切回 Godot 并检查原厂画面。引擎设置可能跨重启保留。仅切换图库不改变运行引擎。
4. 选择「应用模型」再确认。服务可能短暂中断。保持驻车，确认车模、车轮或履带、门盖、灯光、周围目标和其他显示正常。新模型需在本次启动日志中确认加载，缺少确认则自动尝试恢复。日志不能替代目视检查。
5. 更换车模或引擎前点「恢复原厂模型」。这会移除本应用的临时资源，保留当前引擎。卸载前还应切回原先引擎。遇到异常请保持驻车，确认恢复成功后再使用车辆。恢复失败时查看 /run/clyde-models/job.log 和 /run/clyde-models/msg。

## 新模型

| 款式 | 四门与前后备箱 | 外观 |
| --- | --- | --- |
| 苏-27 侧卫 | 前门展示两翼内侧挂载，后门展示外侧挂载，前备箱开启座舱盖，后备箱开启减速板 | 固定蓝灰迷彩，机号 27，隐藏车牌 |
| 堡垒 317 | 前门开工具舱，后门开储物舱，前备箱开驾驶舱圆盖，后备箱开炮塔顶盖 | 固定迷彩和编号 317，隐藏车牌 |
| 赤焰 GT | 原车开合，尾翼随后备箱运动 | 沿用原车车漆、车牌和轮组 |
| 冰川 Touring | 原车开合，增加车顶行李箱 | 沿用原车车漆、车牌和轮组 |
| 荒野 Trail | 原车开合，增加越野车顶装备 | 沿用原车车漆、车牌和轮组 |

五款新模型保留原车根节点、轮组文件和原车控制脚本。仅向两份已核对摘要的 Model Y 场景添加独立子节点。飞机和坦克用自己的材质，保留原车信号节点并隐藏原车外观，关闭替换后不改变用户的车漆和车牌设置。开合跟随原车关节，灯光跟随原车可见性，移动从后轮转动或可用速度属性推算。若实际引擎未提供这些状态，对应联动可能不生效。模型外形不代表车辆边界。

原有 10 款 ARC 针对 Bayberry，也会替换轮组。识别到 Gemini 19 时仅允许浏览 ARC，仍可选择 5 款 Model Y 专用模型。Unreal 保留 Roadster，应用前检查 Bayberry，加载后检查 Poppyseed。检测到其他应用挂载时请先用原工具恢复。

## 构建及测试

从当前源码构建软件无需下载任何模型，也无需原厂文件。只取最新版可用 git clone --depth 1。请在 Linux x86_64 使用 Python 3、Go 1.24.6。SDK 和签名密钥保存在仓库外。

```sh
bash build.sh
go test merge.go download.go merge_test.go download_test.go
python3 "$PLAIDBOX_SDK/sdk.py" pack clyde.models -o dist --sign-key "$PLAIDBOX_KEY"
```

需要完整测试时，在构建后单独运行以下命令。第一条使用同一下载器从公开源验证 16 款模型，将通过校验的文件留在 `packs/v1`。已有本地模型时可跳过。测试只使用临时目录和模拟接口。

```sh
python3 test_downloads.py --save
python3 test.py
python3 test_render.py /path/to/godot3 GLES2
```

在已配置 Edge 和 playwright-core 的 Windows 开发环境运行 `node test.cjs`。模拟测试覆盖兼容性、下载、取消、校验、删除、应用与恢复、引擎切换、回退、旧日志和异常包。未提供本地原车场景时，模拟脚本验证新车模对不匹配原厂资源的拒绝逻辑。另有本地测试使用两份原车场景和模拟车辆接口，在 Godot 3.2 和 3.6.1 中检查新模型的加载与联动。原车场景与私人数据不随新模型发布。

`test_render.py` 使用有图形渲染能力的 Godot 3 桌面程序，直接加载包内资源，在无外部光照和高亮环境下检查颜色、编号、尺寸、接地点和改装材质。无需原车数据。切换到 GLES3 可复测另一条渲染路径。

独立 ZIP 已含编好的材质。仅从原始制作工程重新导入时，在工作室目录中用 Godot 3.6.1 的 GLES3 模式依次运行 `models-src/optimize.gd` 和 `models-src/finish.gd`，再回到仓库运行 `python3 custom_models.py --import` 和 `bash build.sh`。顶点测量在导出阶段完成，车机只读原车包围盒和预存尺寸。

`custom_models.py` 负责生成独立模型包和清单。`generate.py` 根据固定清单生成网页数据和后台命令白名单。修改模型时发布到新的版本路径，同步更新下载地址和签名清单，保留旧版文件供旧客户端使用。`prepare.py` 仅用于重建 ARC 素材，需要原始 arc.tgz。资源来源包括 [ARC10](https://github.com/981773252/tesla-usb-root-mark-panel/releases/tag/v1.0.9) 和 [Roadster Mod](https://github.com/bzmaii/roadster-mod)。离线预览使用 Three.js，许可见 clyde.models/http/THREE-LICENSE.txt。项目与 Tesla 无隶属关系。
