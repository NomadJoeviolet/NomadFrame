# Thread Priority Labels Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans to implement the steps below.

**Goal:** Add belowHigh/aboveHigh and functional priority aliases, using PLANNING as approved.

**Architecture:** Extend the existing Priority enum and FreeRTOS switch. Functional labels are aliases of base priorities; the existing Config interface remains unchanged.

**Tech Stack:** C++23, Arm GNU 14.3, FreeRTOS, CMake/Ninja.

**Spec:** User-approved proposal in this conversation, amended from DECISION to PLANNING and subsequently raising UART/FDCAN workers to REALTIME.

## Global Constraints

- Base priorities map to low=8, belowNormal=16, normal=24, aboveNormal=32, belowHigh=36, high=40, aboveHigh=44, realtime=48.
- Aliases: REALTIME=realtime, COMM=aboveHigh, CONTROL=high, PLANNING=aboveNormal, LOG=belowNormal, BACKGROUND=low.
- Default Config priority remains normal; existing FreeRTOS values remain unchanged.
- UartTask and queue-mode FdcanTask use REALTIME (48); queue-mode CanTask uses COMM (44).
- Work in the current checkout under the user's implementation authorization; preserve unrelated changes. The user subsequently authorized committing and pushing this feature and its parent-repository submodule reference.

## Review Focus

- Every new base priority must be accepted by the backend conversion.
- Aliases must not add duplicate switch cases.
- PLANNING must map to 32; no DECISION alias.
- Queue-mode workers must be covered despite default FDCAN queue mode being disabled.
- Communication callbacks run at the worker's new priority; document the implication.

## Implementation

- [x] Compile a temporary public-API usage probe; confirm the new identifiers are initially missing.
- [x] Update `NomadOS/rtos/objects/thread/types.hpp` and `NomadOS/rtos/platform/freertos/thread/detail/operations.cpp`.
- [x] Assign REALTIME to UART/queue-mode FDCAN and COMM to queue-mode CAN.
- [x] Document all mappings and callback scheduling in `NomadOS/README.md`.
- [x] Recompile the API probe, build the O2 firmware, and build a separate FDCAN queue-enabled configuration.
- [x] Review the diff and run `git diff --check`; record validation results.

## Validation Results

- API probe: missing-name errors before implementation; clean compilation after implementation with `arm-none-eabi-g++ -std=c++23 -Wall -Wextra -Werror -fsyntax-only -I. tmp/thread-priority-check/api.cpp`.
- `cmake --build --preset O2 --parallel 8`: passed, including RTOS ownership verification.
- `cmake --preset O2 -B build/priority-queue-check -DNOMADOS_FDCAN_QUEUE_VERSION=ON` followed by `cmake --build build/priority-queue-check --parallel 8`: passed, including RTOS ownership verification.
- No compiler warnings or errors in either build log. No on-device scheduling test was performed; the current H723 board does not exercise a classic CAN worker.
- Independent read-only review of the initial COMM worker configuration: no findings. The subsequent UART/FDCAN REALTIME adjustment and matching documentation were checked in the final diff. Classic CAN was reviewed from source.
- Root checkout and NomadOS submodule `git diff --check`: passed.
- Both firmware builds were rerun successfully after assigning REALTIME to UART/FDCAN; their logs contain no compiler warnings or errors.
