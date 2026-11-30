@rem 文件基本信息：start-backend.cmd
@rem 目的：在 Windows 交互式会话中以真实 HFSS 模式启动 ArrayLab 后端，并统一控制台编码。
@rem 输入：项目根目录、.venv\Scripts\python.exe 和可选的 app 子目录。
@rem 输出：持续运行的 HTTP 后端服务。
@rem 维护：修改后同步目录索引、部署说明、配置说明和启动测试。

@echo off
setlocal
chcp 65001 >nul
set "PYTHONUTF8=1"
set "PYTHONIOENCODING=utf-8"
set "BUNDLE_ROOT=%~dp0"
if exist "%BUNDLE_ROOT%app\backend" (
  set "APP_ROOT=%BUNDLE_ROOT%app"
) else (
  set "APP_ROOT=%BUNDLE_ROOT%"
)
set "ARRAYLAB_HOST=127.0.0.1"
set "ARRAYLAB_PORT=8000"
set "ARRAYLAB_HFSS_MODE=real"
set "ARRAYLAB_PREDICTOR_MODE=reference"
set "ARRAYLAB_HFSS_DESIGN_NAME=number1"
set "ARRAYLAB_HFSS_MODULE_PATH="
set "ARRAYLAB_HFSS_RUNNER_MODULE_PATH="
set "ARRAYLAB_MODEL_PATH="
set "ARRAYLAB_AVERAGE_PATTERN_PATH="
set "ARRAYLAB_DATA_ROOT=%BUNDLE_ROOT%data"
set "ARRAYLAB_DB_PATH=%BUNDLE_ROOT%data\arraylab.sqlite3"
set "ARRAYLAB_CLEANUP_ENABLED=1"
set "PYTHONPATH=%APP_ROOT%"
cd /d "%APP_ROOT%"
"%BUNDLE_ROOT%.venv\Scripts\python.exe" -m backend.server
exit /b %errorlevel%
