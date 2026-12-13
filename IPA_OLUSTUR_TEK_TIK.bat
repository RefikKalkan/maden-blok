@echo off
chcp 65001 >nul
cd /d "%~dp0"
title Maden Blok - Tek Tikla iPhone 12 (.ipa) Uretici

echo ======================================================================
echo   MADEN BLOK - MAC OLMADAN OTOMATIK iPHONE 12 (.ipa) URETICI
echo ======================================================================
echo.

REM Yeni degisiklik varsa otomatik kaydet
git add -A >nul 2>&1
git diff --cached --quiet || git commit -m "Oyun guncellemesi (iOS IPA derlemesi)" >nul 2>&1

REM Mevcut origin kontrolu
for /f "delims=" %%i in ('git remote get-url origin 2^>nul') do set EXISTING_URL=%%i

if not "%EXISTING_URL%"=="" (
    echo Kayitli GitHub deposu bulundu: %EXISTING_URL%
    set REPO_URL=%EXISTING_URL%
    goto PUSH_NOW
)

echo GitHub'da bos bir depo acmaniz icin tarayicida github.com/new aciliyor...
start https://github.com/new
echo.
echo  1. Acilan sayfada "Repository name" kismina  maden-blok  yazin.
echo  2. Hicbir kutucugu isaretlemeden en alttaki yesil "Create repository" butonuna basin.
echo  3. Gelen sayfadaki  https://github.com/KULLANICI_ADINIZ/maden-blok.git  linkini kopyalayin.
echo.
set /p REPO_URL="Kopyaladiginiz GitHub linkini buraya sag tik ile yapistirip ENTER'a basin: "

if "%REPO_URL%"=="" (
    echo Link bos birakildi! Tekrar denemek icin dosyayi yeniden calistirin.
    pause
    exit /b 1
)

git remote remove origin >nul 2>&1
git remote add origin "%REPO_URL%"

:PUSH_NOW
echo.
echo Proje GitHub bulut macOS sunucusuna gonderiliyor...
git branch -M main
git push -u origin main

if errorlevel 1 (
    echo.
    echo [!] Yukleme sirasinda hata olustu. GitHub giris penceresi acildiysa giris yapip tekrar deneyin.
    pause
    exit /b 1
)

REM .git uzantisini temizleyip Actions ve Releases sayfalarini ac
set CLEAN_URL=%REPO_URL:.git=%
echo.
echo ======================================================================
echo   BASARILI! Bulut macOS sunucusu su an MadenBlok-iPhone12.ipa uretiyor!
echo ======================================================================
echo.
echo  - Acilan tarayici sayfasinda yaklasik 3-4 dakika icinde yesil tik yanacak.
echo  - Derleme bitince "Releases" sayfasindan  MadenBlok-iPhone12.ipa  dosyasini indirin.
echo  - Sideloadly (https://sideloadly.io) programini acip iPhone 12'yi kabloyla takin,
echo    indirdiginiz .ipa dosyasini surukleyip Apple ID'nizle "Start" butonuna basin!
echo.
start "" "%CLEAN_URL%/actions"
pause
