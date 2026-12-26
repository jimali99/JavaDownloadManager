@echo off
setlocal enabledelayedexpansion
title JDM YouTube Video Downloader
cd /d "%~dp0"

echo ========================================================
echo   JDM -- YouTube Video and Audio Downloader
echo ========================================================
echo.

:: Read URL from temp file or command line argument
set "VIDEO_URL="
if exist "%TEMP%\jdm_yt_url.txt" (
    set /p VIDEO_URL=<"%TEMP%\jdm_yt_url.txt"
    del /f /q "%TEMP%\jdm_yt_url.txt" 2>nul
)
if "!VIDEO_URL!"=="" (
    set "VIDEO_URL=%~1"
)
if "!VIDEO_URL!"=="" (
    set /p VIDEO_URL="Enter or paste YouTube video link: "
)

if "!VIDEO_URL!"=="" (
    echo [Info] No URL provided.
    echo Press any key to exit.
    pause >nul
    exit /b 1
)

echo [Target Video]: !VIDEO_URL!
echo [Save Folder]:  %USERPROFILE%\Downloads
echo.

:: 1. Locate yt-dlp executable
set "YTDL_BIN="
if exist "%LOCALAPPDATA%\Programs\Python\Python312\Scripts\yt-dlp.exe" (
    set "YTDL_BIN=%LOCALAPPDATA%\Programs\Python\Python312\Scripts\yt-dlp.exe"
)

:: 2. Check if yt-dlp is in PATH
if "!YTDL_BIN!"=="" (
    where yt-dlp >nul 2>&1
    if !errorlevel! equ 0 set "YTDL_BIN=yt-dlp"
)

:: 3. Test python module
set "USE_PYTHON=0"
if "!YTDL_BIN!"=="" (
    python -m yt_dlp --version >nul 2>&1
    if !errorlevel! equ 0 (
        set "USE_PYTHON=1"
    ) else (
        echo [Setup] Installing yt-dlp YouTube engine...
        python -m pip install --upgrade yt-dlp 2>nul || py -3 -m pip install --upgrade yt-dlp
        set "USE_PYTHON=1"
    )
)

:: Check for session cookies (exported from Chrome extension or saved)
set "COOKIE_OPT="
if exist "%TEMP%\jdm_yt_cookies.txt" (
    echo [Auth] Found active YouTube session cookies. Authenticating...
    set "COOKIE_OPT=--cookies "%TEMP%\jdm_yt_cookies.txt""
) else if exist "%APPDATA%\JavaDownloadManager\youtube_cookies.txt" (
    echo [Auth] Found saved YouTube session cookies. Authenticating...
    set "COOKIE_OPT=--cookies "%APPDATA%\JavaDownloadManager\youtube_cookies.txt""
)

:: Check for supported JavaScript runtime (required by yt-dlp for YouTube EJS challenges)
set "JS_OPT="
set "JS_FOUND="
where deno >nul 2>&1
if !errorlevel! equ 0 (
    set "JS_OPT=--js-runtimes deno"
    set "JS_FOUND=deno"
)
if "!JS_FOUND!"=="" if exist "%USERPROFILE%\.deno\bin\deno.exe" (
    set "JS_OPT=--js-runtimes "deno:%USERPROFILE%\.deno\bin\deno.exe""
    set "JS_FOUND=deno"
)
if "!JS_FOUND!"=="" if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\deno.exe" (
    set "JS_OPT=--js-runtimes "deno:%LOCALAPPDATA%\Microsoft\WinGet\Links\deno.exe""
    set "JS_FOUND=deno"
)
if "!JS_FOUND!"=="" if exist "%LOCALAPPDATA%\Microsoft\WinGet\Packages" (
    for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\DenoLand.Deno_*") do (
        if exist "%%D\deno.exe" (
            set "JS_OPT=--js-runtimes "deno:%%D\deno.exe""
            set "JS_FOUND=deno"
        )
    )
)
if "!JS_FOUND!"=="" (
    where node >nul 2>&1
    if !errorlevel! equ 0 (
        set "JS_OPT=--js-runtimes node"
        set "JS_FOUND=node"
    )
)
if "!JS_FOUND!"=="" if exist "%ProgramFiles%\nodejs\node.exe" (
    set "JS_OPT=--js-runtimes "node:%ProgramFiles%\nodejs\node.exe""
    set "JS_FOUND=node"
)
if "!JS_FOUND!"=="" (
    where bun >nul 2>&1
    if !errorlevel! equ 0 (
        set "JS_OPT=--js-runtimes bun"
        set "JS_FOUND=bun"
    )
)
if "!JS_FOUND!"=="" if exist "%USERPROFILE%\.bun\bin\bun.exe" (
    set "JS_OPT=--js-runtimes "bun:%USERPROFILE%\.bun\bin\bun.exe""
    set "JS_FOUND=bun"
)
if "!JS_FOUND!"=="" (
    where qjs >nul 2>&1
    if !errorlevel! equ 0 (
        set "JS_OPT=--js-runtimes qjs"
        set "JS_FOUND=qjs"
    )
)

if "!JS_FOUND!"=="" (
    echo [ERROR] No supported JavaScript runtime found ^(deno, node, bun, or qjs^).
    echo     YouTube now requires a JS runtime to solve signature and n challenges.
    echo.
    echo     Install one of the following and try again:
    echo       winget install --id DenoLand.Deno -e   ^(recommended by yt-dlp^)
    echo       winget install --id OpenJS.NodeJS.LTS -e
    echo.
    echo     For offline challenge solver scripts, also run:
    echo       python -m pip install -U "yt-dlp[default]"
    echo.
    pause
    exit /b 1
)

:: Check for FFmpeg (needed to merge separate Full HD video + audio streams into MP4)
set "FFMPEG_OPT="
where ffmpeg >nul 2>&1
if !errorlevel! neq 0 (
    if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\ffmpeg.exe" (
        set "FFMPEG_OPT=--ffmpeg-location "%LOCALAPPDATA%\Microsoft\WinGet\Links""
    ) else if exist "C:\ffmpeg\bin\ffmpeg.exe" (
        set "FFMPEG_OPT=--ffmpeg-location "C:\ffmpeg\bin""
    ) else if exist "%LOCALAPPDATA%\Microsoft\WinGet\Packages" (
        for /d %%P in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\Gyan.FFmpeg_*") do (
            for /d %%F in ("%%P\ffmpeg-*") do (
                if exist "%%F\bin\ffmpeg.exe" (
                    set "FFMPEG_OPT=--ffmpeg-location "%%F\bin""
                )
            )
        )
    )
    if "!FFMPEG_OPT!"=="" (
        echo [Warning] FFmpeg was not found on PATH. Full HD video+audio merging may fail
        echo           or fall back to lower quality. Install with:
        echo             winget install --id Gyan.FFmpeg -e
        echo.
    )
)

echo [JS Runtime]: !JS_FOUND!
echo [1/2] Connecting to YouTube and analyzing streams...
echo [2/2] Downloading Full HD video + audio and merging with FFmpeg...
echo.

if "!USE_PYTHON!"=="1" (
    python -m yt_dlp !COOKIE_OPT! --no-playlist --remote-components ejs:github !JS_OPT! !FFMPEG_OPT! -f "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b" --merge-output-format mp4 -P "%USERPROFILE%\Downloads" "!VIDEO_URL!"
) else (
    "!YTDL_BIN!" !COOKIE_OPT! --no-playlist --remote-components ejs:github !JS_OPT! !FFMPEG_OPT! -f "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b" --merge-output-format mp4 -P "%USERPROFILE%\Downloads" "!VIDEO_URL!"
)

if %errorlevel% equ 0 (
    echo.
    echo ========================================================
    echo  SUCCESS! Video downloaded to your Downloads folder!
    echo ========================================================
    echo.
    echo File saved in: %USERPROFILE%\Downloads
    echo.
    timeout /t 5
    exit /b 0
) else (
    echo.
    echo ========================================================
    echo  [ERROR] Download encountered an error.
    echo.
    echo  If YouTube reports "Signature solving failed" or "n challenge solving failed":
    echo  1. Make sure Deno or Node.js is installed and updated.
    echo  2. Run: python -m pip install -U "yt-dlp[default]"
    echo.
    echo  If YouTube asks to "Sign in to confirm you're not a bot"
    echo  or for age-restricted videos:
    echo  1. Make sure you are logged into YouTube in Chrome.
    echo  2. Click "Download YouTube Video" directly on the video
    echo     in Chrome so JDM automatically uses your login session.
    echo ========================================================
    echo.
    pause
    exit /b 1
)
