# SEUS Renewed E2 + Voxy 行级补丁包

一个可执行 jar 补丁包：**jar 内不含 SEUS 源码，也不含目标 zip 的明文或混淆副本**。
它只保存行号编辑指令、新增行的 base64，以及 Voxy 适配自身新增的文件；
运行时读取用户本地的原版 `SEUS_Renewed_E2.zip`，校验 MD5 后重建目标包。

- 目标包：`SEUS_Renewed_E2§b[Voxy支持版].zip`（160 条目，全 DEFLATE，Unix 风格 ZIP）
- 原版：`SEUS_Renewed_E2.zip`（MD5 `95b70aa6fdf7f765e9782fc89787ad83`）
- Java 8 兼容（class major 52）

## 使用

1. 准备原版 `SEUS_Renewed_E2.zip`（MD5 `95b70aa6fdf7f765e9782fc89787ad83`）。
2. 安装 Java 8 或更高版本。
3. 把原版 zip 与 `SEUS_Renewed_E2-Voxy.jar` 放在同一目录，运行：

   ```bash
   java -jar SEUS_Renewed_E2-Voxy.jar
   ```

4. 输出 `SEUS_Renewed_E2§b[Voxy支持版].zip`，放进 `shaderpacks` 即可。

异常提示：缺原版 → `Shaderpack not found!`；MD5 不符 → `MD5 check failed, not the original SEUS Renewed E2 zip!`

## 仓库结构

- `src/voxy/patch/LinePatchMain.java` — Java 源码（Java 8 兼容）
- `build.sh` — Git Bash / Windows 构建脚本
- `resources/patch.txt` — 行级编辑指令（14 个改动文件，171 处编辑）
- `resources/order.txt` — 目标 zip 条目顺序（160 条目）
- `resources/meta.txt` — 目标 zip 条目元数据（含 Unix `create_system=3` 的 version-made-by）
- `resources/add/` — Voxy 适配新增的 13 个文件（另有 1 个新增文件是原版条目的纯改名拷贝，运行时从原版复制，不入库）
- `resources/META-INF/MANIFEST.MF` — jar 清单

## 本地构建

需要 JDK 8+ 与 `jar` 工具：

```bash
bash build.sh
```

构建产物为 `SEUS_Renewed_E2-Voxy.jar`。由于 jar 打包时间戳不同，重建 jar 与发布 jar 的二进制 MD5 可能不一致，
但 jar 内所有条目内容完全一致，且运行时生成的目标包逐字节一致
（目标包 MD5 `668bb45b0ca2c93919ba1c4776a6d693`）。
发布 jar MD5：`7dd6f963506cb1e0c79c2c67398f2d0b`。

## 合规说明

本仓库只发布本适配补丁自身的改动指令与新增文件，不分发 SEUS Renewed E2 的源码、修改版或派生 shaderpack。
`resources/add/` 中的文件均已按 MD5 核对，不含任何原版 zip 内的源码副本；
使用者需自行持有合法取得的原版 zip，补丁包会校验其 MD5，确保只对该原版做增量重建。
