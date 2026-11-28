# NomadFrame

基于 `NomadBSP` 与 `NomadOS` 双子模块的具身机器人实时固件最小工程模板。

## 目录结构

```text
NomadFrame/
├── App/                 # 用户业务代码层（默认仅含 CMakeLists.txt）
├── Boards/              # 可选：项目专属板卡配置与 CubeMX 生成物（优先于 BSP/board/）
├── BSP/                 # Git 子模块 -> NomadBSP（硬件接口、芯片平台与默认参考板）
├── NomadOS/             # Git 子模块 -> NomadOS（启动入口、RTOS 抽象、受管外设与内置库）
├── init.cmd / init.ps1  # Windows 一键子模块绑定与工程初始化脚本（免 ExecutionPolicy 配置）
├── init.sh              # Linux / WSL / macOS 一键初始化脚本
├── CMakeLists.txt       # 根构建入口（板型、RTOS、工具链三正交开关）
└── CMakePresets.json    # Debug / Release / O0~Os 预设
```

## 快速开始（基于 GitHub `Use this template` 创建新项目）

1. 在 GitHub 上点击 **`Use this template` → `Create a new repository`** 创建新业务仓库（例如 `my_robot`）。
2. 克隆新仓库并运行一键初始化脚本（自动补齐 GitHub 模板省略的子模块索引、拉取 `BSP` / `NomadOS`、同步 CMake 工程名并提交绑定）：

   **Windows (PowerShell / CMD):**
   ```powershell
   git clone https://github.com/NomadJoeviolet/my_robot.git
   cd my_robot
   .\init.cmd
   ```

   **Linux / WSL / macOS:**
   ```bash
   git clone https://github.com/NomadJoeviolet/my_robot.git
   cd my_robot
   ./init.sh
   ```

3. 构建固件：
   ```powershell
   cmake --preset Debug
   cmake --build --preset Debug
   ```

## 已绑定工程的日常操作

- **首次克隆已有业务工程**：`git clone --recurse-submodules <repo-url>`（若忘记加参数，运行 `.\init.cmd` 或 `./init.sh` 即可拉齐锁定版本，不会产生多余提交）。
- **拉取上游 `NomadBSP` / `NomadOS` 最新更新**：
  ```powershell
  git submodule update --remote --merge
  git add BSP NomadOS
  git commit -m "更新：同步 BSP 与 NomadOS 子模块版本"
  ```
- **自定义板级 CubeMX 引脚**：将板卡目录置于根下 `Boards/<board_name>/`（含 `board.cmake` 与 `generated/`），构建系统会自动优先采用本地板卡而不修改公共 `BSP` 子模块。
