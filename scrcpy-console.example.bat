@echo off
setlocal
cd /d "%~dp0"

rem ===== 0. Koneksi ke STB =====
rem Opsional: gunakan connect_stb.bat jika tersedia, atau isi variabel STB_ADDR secara manual
if exist "%~dp0connect_stb.bat" (
    call "%~dp0connect_stb.bat" || exit /b 1
) else (
    if "%STB_ADDR%"=="" set "STB_ADDR=192.168.1.100:5555"
    adb.exe connect %STB_ADDR% || exit /b 1
)

rem ===== 1. Pastikan admute berjalan di STB; kalau tidak, berhenti di sini =====
call :admute_running
if not errorlevel 1 (
    echo [OK] admute sudah berjalan di STB.
    goto :admute_ok
)

echo Menjalankan admute di STB...
rem Salin skrip ke STB hanya kalau belum ada (jangan menimpa skrip yang sedang berjalan)
adb.exe -s %STB_ADDR% shell "test -f /data/local/tmp/admute.sh" || adb.exe -s %STB_ADDR% push "%~dp0admute.sh" /data/local/tmp/admute.sh >nul

call :admute_start
if not errorlevel 1 goto :admute_ok

echo Percobaan pertama gagal. Menghapus penanda lama lalu mencoba lagi...
adb.exe -s %STB_ADDR% shell rm -f /data/local/tmp/admute.pid
call :admute_start
if not errorlevel 1 goto :admute_ok

echo.
echo [GAGAL] admute tidak berjalan di STB. scrcpy tidak dijalankan.
echo Pastikan volume STB lebih dari 0, lalu cek log:
adb.exe -s %STB_ADDR% shell tail -n 5 /data/local/tmp/admute.log
pause
exit /b 1

:admute_ok
echo [OK] admute berjalan.

rem ===== 2. Lanjutkan seperti biasa =====
adb.exe -s %STB_ADDR% shell ime set com.wparam.nullkeyboard/.NullKeyboard >nul 2>&1

scrcpy.exe -s %STB_ADDR% --video-codec=h264 --video-encoder=OMX.amlogic.video.encoder.avc --max-size 1800 --max-fps 30 --no-audio --window-title "STB" --show-touches --keyboard=uhid --window-x 0 --window-y 0 --window-borderless --pause-on-exit=if-error %*

adb.exe -s %STB_ADDR% shell ime set com.android.inputmethod.latin/.LatinIME >nul 2>&1
exit /b 0

rem ===== Subrutin =====
:admute_start
adb.exe -s %STB_ADDR% shell "nohup sh /data/local/tmp/admute.sh > /dev/null 2>&1 &"
rem tunggu skrip selesai membaca volume awal (sekitar 1,5 dtk); kalau gagal ia keluar sendiri
timeout /t 4 /nobreak >nul
goto :admute_running

:admute_running
rem sukses (errorlevel 0) hanya kalau proses di pidfile masih hidup DAN benar-benar admute.sh
adb.exe -s %STB_ADDR% shell "P=$(cat /data/local/tmp/admute.pid 2>/dev/null); kill -0 $P 2>/dev/null && tr '\0' ' ' < /proc/$P/cmdline | grep -q admute.sh" >nul 2>&1
exit /b %errorlevel%