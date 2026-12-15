#!/bin/zsh
cd "${0:A:h}/../.." || exit 1
print '仅用于车外备用盒。请在升级前接好已确认的 CH340 接收线与地线，保持 TP9 松开。'
print '工具不会刷写、重启或联网。只记录复位原因、分区、底包版本与异常标记。'
if [[ -x .venv/bin/python ]]; then
  .venv/bin/python tools/boot/observe_boot.py
else
  print '未找到项目的 Python 环境。'
fi
read -r '?按回车关闭。'
