"""parking.py — 天正命令行车位布置与编号工具（复用已测命令 runner）。"""
from __future__ import annotations

from typing import Any

from .axis_grid import format_point

# T20-Arch V10 registers TParkingNumber; the T30-Arch V2 feedback uses the
# TParkingNumber_C alias. Probe the live session instead of guessing by host
# AutoCAD version or installation folder.
PARKING_NUMBER_COMMANDS = ("TParkingNumber", "TParkingNumber_C")


def create_parking_spaces(start_point: Any, end_point: Any, timeout_seconds: float = 30.0) -> dict[str, Any]:
    """TParkingSpace：给起终点，再回车结束。用模型空间实体总数增量验证。"""
    from . import tianzheng_runner

    first, last = format_point(start_point), format_point(end_point)
    result = tianzheng_runner.run_command(
        "TParkingSpace", [first, last, ""], verify_type=None, timeout=timeout_seconds,
    )
    result["ok"] = bool(result.get("success"))
    result["command"] = "TParkingSpace"
    result["input_note"] = "起终点、回车结束；具体生成的实体类型以 type_deltas 为准。"
    return result


def number_parking_spaces(corner1: Any, corner2: Any, side_point: Any,
                          timeout_seconds: float = 30.0) -> dict[str, Any]:
    """框选两角点、回车确认、给编号侧点；按实测注册命令校验 TCH_TEXT 增量。"""
    from . import tianzheng_runner

    c1, c2, side = (format_point(corner1), format_point(corner2), format_point(side_point))
    selected = tianzheng_runner.resolve_command(PARKING_NUMBER_COMMANDS)
    if not selected.get("ok"):
        return {
            "ok": False,
            "success": False,
            "command": None,
            "command_candidates": list(PARKING_NUMBER_COMMANDS),
            "command_probe": selected,
            "error": selected.get("error", "未找到车位编号命令。"),
            "input_note": "未发送绘图命令；请核对当前加载的天正版本及命令注册。",
        }
    command = selected["command"]
    result = tianzheng_runner.run_command(
        command, [c1, c2, "", side], verify_type="TCH_TEXT", timeout=timeout_seconds,
        retry_unaccepted=True,
    )
    result["ok"] = bool(result.get("success"))
    result["command"] = command
    result["command_candidates"] = list(PARKING_NUMBER_COMMANDS)
    result["command_probe"] = selected
    result["input_note"] = ("框选角点1、框选角点2、回车确认、编号侧点；仅以新增 TDbText/TCH_TEXT "
                            "数量验证，编号内容和起始序号需另行核对。")
    return result
