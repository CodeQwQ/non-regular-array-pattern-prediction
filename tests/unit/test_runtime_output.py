"""文件基本信息：tests/unit/test_runtime_output.py

目的：验证 Windows UTF-8 标准输出、控制台日志和版本化启动脚本。
输入：临时日志目录、捕获的标准错误和仓库启动脚本。
输出：pytest 运行时输出编码回归结果。
维护：输出、日志或启动脚本变化同步后端目录索引、验证规范和追踪矩阵。
"""

from pathlib import Path

from backend.logging_utils import configure_logging
from backend.server import configure_console_encoding


def test_console_encoding_reconfigure_is_applied(monkeypatch):
    """验证 stdout 和 stderr 都请求 UTF-8 配置。"""

    class Stream:
        def __init__(self):
            self.calls = []

        def reconfigure(self, **kwargs):
            self.calls.append(kwargs)

    stdout = Stream()
    stderr = Stream()
    monkeypatch.setattr("backend.server.sys.stdout", stdout)
    monkeypatch.setattr("backend.server.sys.stderr", stderr)
    configure_console_encoding()
    assert stdout.calls == [{"encoding": "utf-8", "errors": "backslashreplace"}]
    assert stderr.calls == [{"encoding": "utf-8", "errors": "backslashreplace"}]


def test_logging_writes_chinese_to_file_and_console(tmp_path: Path, capsys):
    """验证中文错误同时进入 UTF-8 文件和控制台 handler。"""

    logger = configure_logging(tmp_path)
    logger.error("工程绑定失败：文件不存在 code=PROJECT_BIND_FAILED")
    captured = capsys.readouterr()
    assert "工程绑定失败" in captured.err
    assert "PROJECT_BIND_FAILED" in (tmp_path / "arraylab.log").read_text(encoding="utf-8")


def test_start_backend_script_enables_utf8():
    """验证版本化 Windows 后端脚本设置 UTF-8 控制台环境。"""

    script = Path("start-backend.cmd").read_text(encoding="utf-8")
    assert "chcp 65001" in script
    assert "PYTHONUTF8=1" in script
    assert "PYTHONIOENCODING=utf-8" in script
