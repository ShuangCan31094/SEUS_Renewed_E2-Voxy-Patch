# SEUS Renewed E2 + Voxy 行级补丁包 (v1.1)

jar 内不含 SEUS Renewed E2 源码，也不含目标 zip 的明文或混淆副本；只保存行级编辑指令、新增行 base64 和 Voxy 适配自身新增文件。运行时读取用户本地原版 `SEUS_Renewed_E2.zip`，校验 MD5 后重建目标包。

- 目标包：`SEUS_Renewed_E2§b[Voxy支持版1.1].zip`（161 条目，全 DEFLATE，Unix create_system=3），MD5 `0f8a5b26863369d458ea631b7c6ae159`
- 原版：`SEUS_Renewed_E2.zip`（MD5 `95b70aa6fdf7f765e9782fc89787ad83`）
- Java 8 兼容（class major 52）
- 这是针对原版的**独立完整补丁**，不依赖其他版本或 overlay。

## 使用

把原版 `SEUS_Renewed_E2.zip` 与 `SEUS_Renewed_E2-Voxy-v1.1.jar` 放同一目录，运行：

```bash
java -jar SEUS_Renewed_E2-Voxy-v1.1.jar
```

输出 `SEUS_Renewed_E2§b[Voxy支持版1.1].zip`。缺原版提示 `Shaderpack not found!`，MD5 不符提示 `MD5 check failed...`。

## 结构

- `src/voxy/patch/LinePatchMain.java` — Java 源码（Java 8）
- `build.sh` — Git Bash / Windows 构建脚本
- `resources/patch.txt` — 行级编辑指令（20 个改动文件，201 处编辑）
- `resources/order.txt` — 目标 zip 条目顺序（161 条目）
- `resources/meta.txt` — 目标 zip 元数据（含 Unix create_system=3 的 version-made-by）
- `resources/add/` — Voxy 新增的 15 个文件（无原版源码副本）
- `resources/META-INF/MANIFEST.MF` — jar 清单

发布 jar MD5：`43a77393ea14878c54169eb202c8a2da`。

## 构建

JDK 8+ 与 `jar` 工具，`bash build.sh`。重建 jar 与发布 jar 二进制 MD5 可能因时间戳不同，但 jar 内条目内容一致，运行输出目标包逐字节一致。

## 合规

只发布本适配补丁自身的改动指令与新增文件，不分发 SEUS Renewed E2 源码、修改版或派生包。`resources/add/` 中文件均经 MD5 核对，不含原版源码副本。
