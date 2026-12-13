@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo ==========================================================
echo   MADEN BLOK - iPhone 11 / 12 Wi-Fi Test Sunucusu
echo ==========================================================
echo.
echo 1. Bilgisayarinizin ve iPhone 12'nin AYNI Wi-Fi aginda oldugundan emin olun.
echo 2. Asagidaki IPv4 adreslerinden "192.168..." ile baslayani iPhone Safari'de acin:
echo    Ornek:  http://192.168.1.XX:8000
echo.
ipconfig | findstr /i "IPv4"
echo.
echo 3. Safari'de oyun acilinca alttaki PAYLAS butonuna basip
echo    "Ana Ekrana Ekle" derseniz iPhone 12'de tam ekran uygulama olarak calisir!
echo ==========================================================
echo Sunucu baslatiliyor (Port 8000)... Kapatmak icin pencereyi kapatin.
python -m http.server 8000 --bind 0.0.0.0
pause
