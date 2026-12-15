#!/bin/bash
cd "$(dirname "$0")" || exit 1
export PYTHONUTF8=1
if command -v python3 >/dev/null 2>&1; then
  python3 box_id.py
  result=$?
else
  echo "请先从 python.org 安装 Python 3.11 或 3.12。"
  result=1
fi
read -r -p "按回车关闭窗口…" _
exit "$result"
