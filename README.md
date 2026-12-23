# NomadFrame

面向实时控制与机器人开发的嵌入式 C++23 固件工程模板

[![C++23](https://img.shields.io/badge/C%2B%2B-23-blue)](https://en.cppreference.com/w/cpp/23)
[![CMake](https://img.shields.io/badge/CMake-3.22%2B-064F8C)](https://cmake.org/)
[![RTOS](https://img.shields.io/badge/RTOS-FreeRTOS-brightgreen)](https://github.com/NomadJoeviolet/NomadOS)
[![MCU](https://img.shields.io/badge/MCU-STM32-03234B)](https://github.com/NomadJoeviolet/NomadBSP)

NomadFrame 是基于 C++23 构建的嵌入式固件工程框架，由板级硬件层 [NomadBSP](https://github.com/NomadJoeviolet/NomadBSP)、实时操作系统与受管外设层 [NomadOS](https://github.com/NomadJoeviolet/NomadOS) 以及应用目录 `App/` 三部分组成。

开发者在 STM32CubeMX 中正常配置时钟、引脚、DMA 与中断并生成代码，框架在构建阶段只读接入生成目录，自动接管 `main()`、启动文件、时基桥接与已生成外设句柄。应用层代码统一包含 `<NomadOS/NomadOS.hpp>` 和 `<BSP/bsp.hpp>`，通过静态 RTOS 对象、信号槽与异步外设接口（`os::Uart`、`os::Fdcan`、`os::Can`、`os::Spi`、`os::I2c`、`os::Usrt`）编写控制逻辑，同时可直接使用内置的 `ETL`、`units` 与 `Eigen` 库。

## 环境要求

- **CMake** `3.22` 或更高版本，搭配 **Ninja** 构建器
- **Arm GNU Toolchain**（`arm-none-eabi-gcc` `13` 或更高版本，需支持 C++23）
- **Git**（Windows 下初始化脚本会自动开启 `core.longpaths` 支持深层子模块路径）

## 快速开始

### 1. 创建并初始化工程

**基于 GitHub 模板新建项目（推荐）**

在 GitHub 页面点击 **`Use this template` -> `Create a new repository`** 创建新仓库（例如 `my_robot`），克隆到本地后执行初始化脚本（自动绑定并拉取 `BSP` 与 `NomadOS` 子模块，将 CMake 工程名同步为当前目录名并生成初始提交）：

```powershell
# Windows (CMD 或 PowerShell)
git clone https://github.com/<your-account>/my_robot.git
cd my_robot
.\init.cmd
```

```bash
# Linux / macOS / WSL
git clone https://github.com/<your-account>/my_robot.git
cd my_robot
./init.sh
```

**直接克隆本仓库或已初始化的业务仓库**

```bash
git clone --recurse-submodules https://github.com/NomadJoeviolet/NomadFrame.git
cd NomadFrame
```

若克隆时漏加 `--recurse-submodules`，在仓库根目录执行一次 `.\init.cmd` 或 `./init.sh` 即可拉齐锁定的子模块版本。

### 2. 编译默认参考板固件

内置默认板卡为 `dm_mc02_h723`（`STM32H723VGT6`），开箱可直接编译：

```bash
cmake --preset O2
cmake --build --preset O2
```

使用 VS Code CMake Tools 插件时，打开工程根目录并选择 `O2`、`Debug` 或 `Release` 预设点击构建即可。链接结束后终端会输出各内存分区占用，并自动运行 RTOS 内核中断入口校验。

### 3. 编写第一个业务模块

`main()` 已由 `NomadOS` 内部实现，应用层无需编写入口函数。新建 `App/app.cpp`（`App/CMakeLists.txt` 会自动收录 `App/` 下除 `App/board/` 以外的全部 `.c` / `.cpp` 文件）：

```cpp
#include <array>
#include <cstdint>
#include <span>
#include "BSP/bsp.hpp"
#include "NomadOS/NomadOS.hpp"

namespace {

using HostUart = os::Uart<1>;
using MotorCan = os::Fdcan<1>;

// STM32H7 的普通 DMA 不能访问默认 DTCMRAM，接收缓冲放入 RAM_D2（自动按 32 字节对齐）
RAM_D2_BSS std::array<std::uint8_t, 64> uartRxBuf{};
std::array<std::uint8_t, 64> uartFrameBuf{};

struct Command {
    float targetTorque{};
};
constinit os::rtos::MessageQueue<Command, 4> cmdQueue{};

// InitPostEnv（阶段 85）：在硬件中断开启前完成队列初始化与接收信号订阅
InitPostEnv(prepareApp) {
    if (!cmdQueue.init()) os::panic("cmdQueue init failed");

    HostUart::onReceive.connect([](std::span<const std::uint8_t> frame) {
        if (!frame.empty()) {
            const Command cmd{static_cast<float>(frame[0]) * 0.1f};
            (void)cmdQueue.sendFromThread(cmd, 0U);
        }
    });
    MotorCan::onReceive.connect([](const os::fdcan::RxFrame& rx) {
        (void)rx; // 在此解析电机反馈帧
    });
}

// InitLate（阶段 95）：待全部模块的队列与信号订阅就绪后统一启动外设收发
InitLate(startAppPeripherals) {
    if (HostUart::init() != HostUart::Status::ok ||
        HostUart::start<os::TransferMode::dma>({
            .mode = os::uart::Mode::single_frame,
            .rx_buffer = uartRxBuf,
            .frame_buffer = uartFrameBuf,
        }) != HostUart::Status::ok) {
        os::panic("HostUart start failed");
    }

    if (MotorCan::init() != MotorCan::Status::ok ||
        MotorCan::start() != MotorCan::Status::ok) {
        os::panic("MotorCan start failed");
    }
}

// 注册 2048 B 静态栈控制线程，待全部 InitLate 完成后由内核统一唤醒执行
CREATE_THREAD_STATIC(controlTask, 2048, nullptr, os::rtos::thread::Priority::CONTROL) {
    (void)argument;
    const auto period = os::rtos::Clock::ticksFromMsCeil(2U);
    auto nextWake = os::rtos::Clock::nowTicks();
    Command latest{};

    for (;;) {
        (void)cmdQueue.receiveFromThread(latest, 0U);

        const std::array<std::uint8_t, 8> txPayload{};
        const MotorCan::TxHeader header{.id = 0x200U, .length = 8U};
        (void)MotorCan::transmit(header, txPayload.data());

        nextWake += period;
        (void)os::delay_until(nextWake); // 500 Hz 固定节拍闭环
    }
}

} // namespace
```

保存后运行 `cmake --build --preset O2` 即可将该模块编译进固件。

## 基本概念

以一块运行 FreeRTOS 的 `STM32H723` 控制板为例：FDCAN1 驱动关节电机，UART1 连接上位机，SPI2 读取 IMU，一个 500 Hz 线程负责周期控制解算。各个概念在框架中的对应关系如下：

| 概念 | 在这个例子中的对应实现 |
| :--- | :--- |
| 目录结构 | 仓库根下固定为 `App/`（业务源码与项目专属板卡）、`BSP/`（硬件抽象子模块）、`NomadOS/`（系统层子模块） |
| 板级与生成物接入 | `select_board.cmake` 按 `App/board/<name>` -> `BSP/board/<name>` 顺序解析板卡；`cube.cmake` 只读接入 CubeMX 生成目录并自动拆分 `bsp::initCore()` 与 `bsp::initPeripherals()` |
| 分阶段启动时序 | 最高优先级 `startup` 线程按序完成外设硬件初始化、全局 C++ 构造、`CREATE_THREAD_STATIC` 任务创建暂挂、`InitPostEnv` 资源与订阅准备及 `InitLate` 外设统一启动，最后一次性放行全部工作线程 |
| 受管外设 | CubeMX 生成 `huart1`、`hfdcan1`、`hspi2` 后，`NomadOS` 自动开放 `os::Uart<1>`、`os::Fdcan<1>`、`os::Spi<2>`；未调用 `init()` 的端口不占静态内存且保留原生 HAL 回调 |
| RTOS 与时间单位 | `StaticThread`、`Mutex`、`Semaphore`、`MessageQueue`、`Timer` 通过对齐字节数组隐藏底层控制块，不向应用层暴露 `FreeRTOS.h`；超时接口直接接受 `units::time::milliseconds` |
| 芯片内存段控制 | `<BSP/bsp.hpp>` 引入当前型号的 `memory.hpp`（如 `RAM_D1_DATA`、`RAM_D2_BSS`、`ITCMRAM_CODE`），显式控制 DMA 缓冲与高频代码放置区域 |
| 嵌入式工具库 | 默认链接 `etl::etl`（无堆定长容器）、`units::units`（物理量纲编译期检查）与 `eigen`（矩阵与刚体运动学运算） |

## 接入自定义板卡

在业务项目中添加自定义硬件板卡无需改动 `BSP/` 子模块，将板卡目录放置在 `App/board/<board_name>/` 下即可优先命中：

1. **使用 CubeMX 生成工程**：将 `.ioc` 保存在 `App/board/my_board/generated/` 下，`Project Manager -> Toolchain / IDE` 选择 **CMake**：
   - 不要勾选 CubeMX 内置的 FreeRTOS / CMSIS-RTOS / ThreadX（内核由 `NomadOS` 接管，误勾会在 CMake 配置阶段直接报错提示）；
   - 若某外设需使用 `NomadOS` 的中断或 DMA 异步托管模式，在 `Project Manager -> Advanced Settings -> Register Callback` 中将该外设设为 `ENABLE`；
   - 在 `NVIC` 页面将受管通信外设及其关联 DMA 的抢占优先级设为 `5 ~ 14`（4 位优先级下勿保留默认的 `0`，串口 RX DMA 设为 `Circular` 模式），随后点击 **Generate Code**。

2. **创建 `App/board/my_board/board.cmake`**：声明芯片与内核参数（以 `STM32H723VGT6` 为例）：

```cmake
set(BSP_GENERATED_DIR "${CMAKE_CURRENT_LIST_DIR}/generated")
set(BSP_IOC_FILE "${BSP_GENERATED_DIR}/my_board.ioc")
set(BSP_PLATFORM ST)
set(BSP_SERIES H7)
set(BSP_DEVICE STM32H723)
set(BSP_MCU STM32H723VGT6)
set(BSP_DEVICE_STARTUP startup_stm32h723xx)
set(BSP_DEVICE_MEMORY_LAYOUT STM32H723XG_FLASH)
set(BSP_CPU_ARCHITECTURE arm)
set(BSP_CPU_CORE cortex-m7)
set(BSP_CPU_FPU fpv5-d16)
set(BSP_CPU_FLOAT_ABI hard)
set(BSP_CPU_CORES 1)
set(BSP_CPU_NVIC_PRIORITY_BITS 4)
```

3. **指定板型构建**：修改根 `CMakeLists.txt` 中的 `BSP_BOARD` 默认值，或在命令行传入（在同一构建目录切换板型需附加 `--fresh` 或清理构建目录）：

```bash
cmake --preset O2 --fresh -DBSP_BOARD=my_board
cmake --build --preset O2
```

   默认 `BSP_STARTUP_LINKER_SOURCE=FRAMEWORK` 当前已内置 `STM32H723` 与 `STM32G474` 的启动文件、多域链接脚本与 `memory.hpp`；接入其他型号或希望使用板卡自身的启动文件、链接脚本（`<board>/<编译器族>/` 优先于 `generated/`，链接脚本中需包含 `.nomados_init` 初始化表段，详见 `BSP/README.md`）与可选 `memory.hpp` 时，附加 `-DBSP_STARTUP_LINKER_SOURCE=BOARD` 即可。

后续在 CubeMX 中调整外设或引脚并重新点击 Generate Code 后，直接执行构建即可自动增量编译并刷新可用外设掩码。

## CMake 预设与编译选项

### 构建预设（`CMakePresets.json`）

| 预设名 | 编译参数 | 适用场景 |
| :--- | :--- | :--- |
| `Debug` / `O0` | `Debug`（`-O0 -g3`） | 源码级单步断点调试 |
| `O2` | `Debug`（`-O2 -g3`） | 上板联调与性能测试推荐配置，兼具运行性能与完整调试信息 |
| `O1` / `O3` / `Os` / `Oz` | `Debug`（对应优化等级 + `-g3`） | 不同优化等级下的对比测试 |
| `Release` | `Release`（`-Os -g0`） | 生产发布构建 |

### 常用配置项

| 名称 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `BSP_BOARD` | `dm_mc02_h723` | 目标板卡名，优先查找 `App/board/<BSP_BOARD>`，回退查找 `BSP/board/<BSP_BOARD>` |
| `BSP_STARTUP_LINKER_SOURCE` | `FRAMEWORK` | 启动文件、链接脚本与 `memory.hpp` 来源：`FRAMEWORK` 采用框架芯片目录，`BOARD` 采用当前板卡目录（`<编译器族>/` 优先于 `generated/`） |
| `NOMADOS_RTOS` | `freertos` | RTOS 内核实现（`NomadOS/rtos/platform/` 下的目录名） |
| `FIRMWARE_TOOLCHAIN` | `gcc-arm-none-eabi` | 交叉编译工具链 |
| `NOMADOS_FDCAN_QUEUE_VERSION` | `OFF` | `OFF` 为中断直通低延迟版；`ON` 为带 RX 队列与共享 `FdcanTask` 线程版 |
| `NOMADOS_CAN_QUEUE_VERSION` | `OFF` | `OFF` 为中断直通版；`ON` 为带 RX 队列与共享 `CanTask` 线程版 |
| `NOMADOS_RTOS_DYNAMIC_THREADS` | `OFF` | 默认关闭内核动态堆（`0 B` 堆开销）；设为 `ON` 可启用动态栈线程 `DynamicThread` 与 FreeRTOS `heap_4`（默认 `24576 B`，可通过 `NOMADOS_RTOS_HEAP_BYTES` 覆盖） |
| `NOMADOS_<PERIPH>_RUNTIME_MASK` | `BSP_<PERIPH>_AVAILABLE_MASK` | 受管外设逻辑端口位掩码（默认开放板级已生成的全部实例；可在 `App/CMakeLists.txt` 按需收敛或设为 `0u` 关闭） |

## 子模块更新与组件文档

同步上游 `NomadBSP` 与 `NomadOS` 的最新主线提交：

```bash
git submodule update --remote --merge
git add BSP NomadOS
git commit -m "更新：同步 BSP 与 NomadOS 子模块版本"
```

- **[NomadBSP 文档](https://github.com/NomadJoeviolet/NomadBSP)**：STM32 各系列外设支持列表、底层 `Backend` 接口、内存段放置宏与 CubeMX 接入细节
- **[NomadOS 文档](https://github.com/NomadJoeviolet/NomadOS)**：启动阶段钩子、静态 RTOS 对象、`Signal` 信号槽与各通信外设 API 用法
