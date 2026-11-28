#!/usr/bin/env bash
set -euo pipefail

NO_COMMIT=0
if [[ "${1:-}" == "--no-commit" ]]; then
    NO_COMMIT=1
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_ROOT"

if [[ ! -e ".git" ]]; then
    echo "错误：当前目录不是 Git 仓库根目录，请先克隆项目仓库后再执行 ./init.sh" >&2
    exit 1
fi
if [[ ! -f ".gitmodules" ]]; then
    echo "错误：未找到 .gitmodules 配置文件。" >&2
    exit 1
fi

REBOUND=0
while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    key="${line%% *}"
    path="${line#* }"
    name="${key#submodule.}"
    name="${name%.path}"
    url="$(git config -f .gitmodules "submodule.${name}.url")"
    branch="$(git config -f .gitmodules --default main "submodule.${name}.branch")"

    if git ls-files --stage -- "$path" | grep -q '^160000 '; then
        echo "[NomadFrame] 子模块 '$path' 索引已存在，执行同步与拉取..."
        continue
    fi

    echo "[NomadFrame] 检测到 Use this template 派生仓库缺失 '$path' gitlink，正在绑定..."
    if [[ -d "$path" && ! -e "$path/.git" ]]; then
        if [[ -z "$(ls -A "$path")" ]]; then
            rmdir "$path"
        else
            echo "错误：目录 '$path' 非空且不是 Git 仓库，请先清理后再运行初始化脚本。" >&2
            exit 1
        fi
    fi
    git submodule add -f -b "$branch" -- "$url" "$path"
    REBOUND=1
done < <(git config -f .gitmodules --get-regexp '^submodule\..*\.path$')

git submodule sync --recursive
git submodule update --init --recursive
git config push.recurseSubmodules check

PROJECT_RENAMED=0
FOLDER_NAME="$(basename "$REPO_ROOT")"
TARGET_NAME="$(printf '%s' "$FOLDER_NAME" | sed 's/[^A-Za-z0-9_]/_/g; s/^\([0-9]\)/_\1/')"
if [[ -n "$TARGET_NAME" && "$TARGET_NAME" != "NomadFrame" && -f "CMakeLists.txt" ]]; then
    if grep -q 'project(NomadFrame LANGUAGES C CXX ASM)' CMakeLists.txt; then
        sed -i "s/project(NomadFrame LANGUAGES C CXX ASM)/project(${TARGET_NAME} LANGUAGES C CXX ASM)/" CMakeLists.txt
        git add -- CMakeLists.txt
        PROJECT_RENAMED=1
        echo "[NomadFrame] 已将 CMake 工程名同步为 '${TARGET_NAME}'"
    fi
fi

if [[ "$NO_COMMIT" -eq 0 && ( "$REBOUND" -eq 1 || "$PROJECT_RENAMED" -eq 1 ) ]]; then
    git add -- .gitmodules
    if ! git diff --cached --quiet; then
        git commit -m "初始化：绑定 BSP 与 NomadOS 子模块"
    fi
fi

echo "[NomadFrame] 初始化完成！可执行 'cmake --preset Debug && cmake --build --preset Debug' 构建固件。"
