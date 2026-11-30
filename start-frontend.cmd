@rem 文件基本信息：start-frontend.cmd
@rem 目的：使用随包 Node.js 和已构建的 Vue 页面启动 ArrayLab 前端。
@rem 输入：部署目录中的 node.exe、app\frontend\node_modules 和 dist。
@rem 输出：持续运行的 Vite preview 前端服务。
@rem 维护：修改后同步目录索引、部署说明、配置说明和启动测试。

@echo off
setlocal
chcp 65001 >nul
set "BUNDLE_ROOT=%~dp0"
if exist "%BUNDLE_ROOT%app\frontend\dist" (
  set "APP_ROOT=%BUNDLE_ROOT%app"
) else (
  set "APP_ROOT=%BUNDLE_ROOT%"
)
cd /d "%APP_ROOT%\frontend"
"%BUNDLE_ROOT%node\node.exe" ".\node_modules\vite\bin\vite.js" preview --host 127.0.0.1 --port 5173 --strictPort
exit /b %errorlevel%
