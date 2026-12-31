# One UI 7 (Android 15) для Xiaomi Redmi Note 7 (`lavender`)

Очищенный (debloated) порт **Samsung One UI 7 / Android 15** (`Oneui-qssi_64-15`, билд `S928BXXU4ZXKZ`, 64-bit only) на базе вендора **crDroid 11.7 (Android 15)** для **Xiaomi Redmi Note 7 (`lavender`, Snapdragon 660 / `SDM660`, ARMv8.0-A)**.

> **Готовая сборка (образы `boot`, `vendor`, `system` + пребилд `audio_service_64` + `SHA256SUMS.txt`) выложена в разделе [Releases](https://github.com/zlaer/lavender-oneui/releases).**

---

## Что внутри

- **База системы:** `Oneui-qssi_64-15-S928BXXU4ZXKZ` (Android 15, SDK 35, `ro.build.version.oneui=70000`, `ro.build.version.sep=160000`).
- **Агрессивный debloat:** вырезано ~3.17 ГБ мусора, AI-функций Samsung/Galaxy AI, Bixby, Knox, телеметрии (`QCC`, `sdhms`) и тяжёлых дубликатов — оставлена чистая One UI + Google Play Services / Play Store.
- **База вендора:** `crDroidAndroid-15.0-20250814-lavender-v11.7` (`plat_sepolicy_vers: 202404`, ядро 4.19, `vendor` расширен до `700 MiB`).
- **Рекавери:** OrangeFox R12.0 (kernel 4.19).

### Почему One UI 7, а не One UI 8?
- Бинарники **One UI 8 (`a15x`, Android 16)** содержат безусловные инструкции **ARMv8.2 / LSE**, из-за чего падают с `SIGILL` на процессоре **Snapdragon 660 (ARMv8.0-A)**.
- В качестве вендора также отбросили `crDroid 12.12` (Android 16) из-за несовместимости ABI `libbinder_ndk.so` и версий SEPolicy (`202504` vs `202404`).

---

## Статус работы

| Компонент | Статус | Примечания |
|---|---|---|
| Система, UI, плавность | Работает | Рендер через `SkiaGL` (Vulkan отключён для Adreno 512) |
| Сенсор и яркость экрана | Работает | Родной экран `1080×2340` (по умолчанию в One UI включён масштаб `810×1755`) |
| Wi-Fi (2.4 / 5 ГГц 11ac) | Работает | Исправлен таймаут APF/DHCP патчем `libwifi-hal.so` (433 Мбит/с, `0%` потерь) |
| Bluetooth | Работает | Включается и стабилен после удаления мёртвого `bluetooth_audio.xml` из VINTF |
| USB ADB и `scrcpy` | Работает | `configfs=2`, `uid=0` (`scrcpy --no-audio`) |
| Зарядка батареи (железо) | Работает | Реально заряжается (~540–800 mA); иконка/% в статус-баре не обновляются вживую |
| Звук (`audioserver`) | Стабилен | Кастомный 64-битный `audio_service_64` + чистый `audio_effects.xml` (без краш-лупа) |
| Камера и плитка фонарика | Не работает | `camera.sdm660.so` только 32-битный, а `Oneui-qssi_64-15` — чисто 64-битная сборка |
| Вибромотор | Отключён | Заглушен в `libandroid_servers.so` ради устранения `SIGABRT` (`bad_optional_access`) |
| Передача файлов по USB (MTP) | Нестабильно | `MtpService` не поднимается с `ffs.mtp`; для файлов рекомендуется `adb push/pull` |

### Полезные мелочи
- **Фонарик физически жив!** Стандартная плитка ломается из-за отсутствия 32-битного Camera HAL, но диоды доступны напрямую через `sysfs`:
  - `/sys/class/leds/led:torch_0/brightness` (`max=1000`, trigger `torch0_trigger`)
  - `/sys/class/leds/led:switch_0/brightness` (`max=255`, trigger `switch0_trigger`)
- **Экран на ПК через `scrcpy`:**
  ```bat
  scrcpy --no-audio --video-bit-rate=15M --max-fps=60
  ```
  (`--no-audio` нужен, так как в текущей `audio_policy` отсутствует виртуальный вход `Remote Submix In`).
- **Вернуть родное разрешение `1080×2340` (`420 dpi`):**
  ```sh
  adb shell wm size reset
  adb shell wm density reset
  ```

---

## Все применённые патчи и фиксы

1. **Расширение раздела `vendor`:** удалены неиспользуемые динамические разделы `product` и `system_ext`, `vendor` расширен с `~631 MiB` до `700 MiB` (`lptools` + `resize2fs`), `system` — `3648 MiB` (`3,825,205,248` байт).
2. **VINTF и `init` вендора ([`scripts/patch-a15-v3.sh`](scripts/patch-a15-v3.sh)):**
   - Во всех 23 XML в `/vendor/etc/vintf/` снижена версия `9.0` → `8.0`.
   - Закомментирован `wait_for_prop vendor.sys.listeners.registered true` в `init.target.rc` и `init.device.rc`.
   - Починен `fstab.qcom` (в `vendor` и ramdisk `boot.img`): убраны `system_ext`/`product`, `avb`, `fileencryption`, `metadata_encryption`, `inlinecrypt`, `fsverity`, `checkpoint=fs`.
3. **Кастомный 64-битный Audio HAL ([`src/audio_service_64.c`](src/audio_service_64.c), [`src/build-audio64.sh`](src/build-audio64.sh)):**
   - В `crDroid 11.7` бинарник `android.hardware.audio.service` был 32-битным (в One UI 7 нет `/system/bin/linker`).
   - Написан и собран с нуля минимальный 64-битный ARMv8.0-A сервис (**4,776 байт**, `clang-21 -target aarch64-linux-android35 -march=armv8-a`, `ld.lld`), регистрирующий `IDevicesFactory@7.1` и `IEffectsFactory@7.0`.
4. **Патч `libvibratorservice.so` ([`patches/patch-vibrator.py`](patches/patch-vibrator.py)):**
   - В MysticGSI отсутствовал символ `_ZThn40_...BnVibratorCallback10onTransact...` (`UnsatisfiedLinkError`).
   - Вставлен 20-байтный ARM64 thunk в `0x2f700`, пересобрана таблица `ANDROID_RELA` (`APS2`), исправлен `.dynsym[110]`.
5. **Патч `libandroid_servers.so`:** 2 инструкции в `VibratorManagerService` для обхода `SIGABRT: std::bad_optional_access` (возвращает `0L` и пустой `int[0]`).
6. **Патч `services.jar` ([`patches/patch-services-jar.py`](patches/patch-services-jar.py)):**
   - `HealthRegCallbackAidl.onRegistration`: пропуск `ISehHealth.registerCallback()`, когда `null`.
   - `BatteryService.onStart`: убрано 60-секундное зависание Watchdog — прямое чтение `getHealthInfo()` (с fallback `batteryLevel=50`) и инициализация `mSehHealthInfo` / `mLastSehHealthInfo`.
   - `SystemServer.startOtherServices`: пропуск `StartKnoxGuard` (вечное ожидание `ISehKg/default`).
   - `GnssLocationProviderSec.<init>`: `nop` регистрации на удалённый protected-broadcast `sdhms` (`ISSUE_TRACKER_ONOFF`).
7. **Исправление `netbpfload.rc` ([`scripts/polish-first-boot.sh`](scripts/polish-first-boot.sh)):** раскомментированы `capabilities`, `group`, `rlimit memlock`, добавлен `setprop bpf.progs_loaded 1` (убрало 67-секундный дедлок `NetdUpdatable`).
8. **Отключение Dolby / SoundTrigger / 32-битного OMX / QCC / `sdhms`:**
   - Отключены `dax-default.xml`, `android.hardware.soundtrigger@2.3`, 32-битный `android.hardware.media.omx@1.0`.
   - Удалены `/system/priv-app/SamsungDeviceHealthManagerService` (`sdhms`) и `/system/system_ext/app/QCC`.
   - Включены `c2.android.*` кодеки (`debug.stagefright.ccodec=4`, `media.stagefright.enable-omx=0`).
9. **Переключение графики на SkiaGL:** `debug.hwui.renderer=skiagl`, `ro.hwui.use_vulkan=false`, `ro.hwui.disable_vulkan=true`, `debug.renderengine.backend=skiaglthreaded` (устранило чёрный экран после `enable_screen`).
10. **Устранение краш-лупа `audioserver` ([`patches/audio_effects.xml`](patches/audio_effects.xml)):**
    - Заменён `/vendor/etc/audio_effects.xml` на чистый конфиг только с рабочими 64-битными библиотеками (`bundle`, `reverb`, `downmix`, `loudness_enhancer`, `dynamics_processing`, `visualizer`) — устранило 50+ tombstones от `dirac`, `misoundfx`, `dvl` и 32-битного `volume_listener`.
11. **Починка Bluetooth ([`scripts/fix-live-issues.sh`](scripts/fix-live-issues.sh)):**
    - Вынесен `/vendor/etc/vintf/manifest/bluetooth_audio.xml` из `vintf/manifest/` (главный поток `com.android.bluetooth` вис в ожидании `IBluetoothAudioProviderFactory/default`), выставлены `persist.bluetooth.bluetooth_audio_hal.disabled=true`, `ro.bluetooth.a2dp_offload.supported=false`, `persist.bluetooth.a2dp_offload.disabled=true`.
12. **Починка USB / ADB ([`patches/zbootlog.rc`](patches/zbootlog.rc)):**
    - Убран преждевременный `start adbd` до монтирования `/dev/usb-ffs/adb` и убран принудительный `sys.usb.configfs 1`, ломавший `USB Gadget HAL` (`configfs=2`).
13. **Починка Wi-Fi IPv4 DHCP ([`patches/patch-wifi-hal.py`](patches/patch-wifi-hal.py)):**
    - На старом драйвере `qca_cld` функция `WifiHAL::wifi_read_packet_filter` (`APF`) вешала поток `WifiClientModeImpl` на **10.24 сек** на каждом вызове, из-за чего `DhcpClient` вообще не успевал отправить `DHCPDISCOVER` до таймаута.
    - 40-байтный патч `/vendor/lib64/libwifi-hal.so` отключает APF (`*version=0`, `*max_len=0`, `wifi_read_packet_filter` → `-3`, `wifi_enable_packet_filter` → `0`). После этого DHCP получает IP мгновенно.

> **Примечание:** в текущей сборке всё ещё активен отладочный сервис `zbootlog` (пишет `/cache/boot_all.txt`) и `ignore_loglevel loglevel=7` в `boot.img` — при желании их можно отключить.

---

## Установка готовой сборки (из Releases)

> **Внимание:** прошивка экспериментальная. **НИКОГДА** не стирайте `persist`, `modemst1`, `modemst2`, `fsg`, `fsc`, `aboot`/`abl`/`xbl` и GPT. Сделайте бэкап важных разделов заранее.

### 1. Скачайте и соберите образы
Скачайте все файлы из последнего релиза в одну папку, проверьте хэши из `SHA256SUMS.txt` и распакуйте `zstd`:
- **Linux / WSL:**
  ```bash
  cat system-lavender-oneui7.img.zst.part* > system-lavender-oneui7.img.zst
  sha256sum -c SHA256SUMS.txt --ignore-missing
  zstd -d boot-lavender-oneui7.img.zst
  zstd -d vendor-lavender-oneui7.img.zst
  zstd -d system-lavender-oneui7.img.zst
  ```
- **Windows (`cmd`):**
  ```bat
  copy /b system-lavender-oneui7.img.zst.part00+system-lavender-oneui7.img.zst.part01 system-lavender-oneui7.img.zst
  ```
  *(затем распакуйте `.zst` через 7-Zip / WinRAR / `zstd -d`)*

### 2. Подготовка разделов в OrangeFox R12.0 (kernel 4.19)
Загрузитесь в **OrangeFox R12.0 (4.19)**, предварительно прошив базу `crDroidAndroid-15.0-20250814-lavender-v11.7.zip` (чтобы создать таблицу динамических разделов и актуальную разметку `super`/`odm`).

В терминале OrangeFox (или через `adb shell`):
```sh
lptools remove product 2>/dev/null || true
lptools remove system_ext 2>/dev/null || true
lptools resize vendor 734003200
lptools resize system 3825205248
```

### 3. Прошивка образов
```sh
adb push boot-lavender-oneui7.img /tmp/
adb push vendor-lavender-oneui7.img /tmp/
adb push system-lavender-oneui7.img /tmp/

adb shell "dd if=/tmp/boot-lavender-oneui7.img of=/dev/block/by-name/boot bs=4M conv=fsync"
adb shell "dd if=/tmp/vendor-lavender-oneui7.img of=/dev/block/mapper/vendor bs=4M conv=fsync"
adb shell "dd if=/tmp/system-lavender-oneui7.img of=/dev/block/mapper/system bs=4M conv=fsync"
adb shell "sync && e2fsck -fn /dev/block/mapper/vendor && e2fsck -fn /dev/block/mapper/system"
```

### 4. Форматирование данных и первый запуск
В OrangeFox выполните **Format Data (`yes`)** + очистку `cache`, затем перезагрузитесь в систему. Первый запуск занимает около 1–2 минут (`dex2oat`).

---

## Структура репозитория

```text
lavender-oneui/
├── README.md
├── src/
│   ├── audio_service_64.c         # Кастомный 64-битный Audio HAL (ARMv8.0-A)
│   └── build-audio64.sh           # Сборка через clang-21 + ld.lld (WSL)
├── patches/
│   ├── patch-vibrator.py          # ARM64 thunk + APS2 ANDROID_RELA для libvibratorservice.so
│   ├── patch-services-jar.py      # 4 байткод-патча для services.jar
│   ├── patch-wifi-hal.py          # Отключение APF в libwifi-hal.so (фикс IPv4 DHCP)
│   ├── audio_effects.xml          # Чистый 64-битный конфиг эффектов (без краш-лупа)
│   └── zbootlog.rc                # USB-контроллер + отладочный логгер (configfs=2)
└── scripts/
    ├── debloat-and-pack-qssi.sh   # Debloat One UI 7 QSSI и сборка ext4
    ├── patch-a15-v3.sh            # Базовые патчи вендора и boot.img
    ├── disable-dolby.sh           # Отключение Dolby Atmos
    ├── fix-audio-effects.sh       # Отключение spatializer/dap
    ├── disable-soundtrigger.sh    # Отключение soundtrigger@2.3
    ├── polish-first-boot.sh       # SkiaGL, netbpfload.rc, удаление sdhms
    ├── fix-omx-and-qcc.sh         # Отключение 32-bit OMX и удаление QCC
    └── fix-live-issues.sh         # Фиксы audioserver XML, Bluetooth и USB configfs
```

---

## Благодарности
- **MysticGSI** — за базу `Oneui-qssi_64-15` (`S928BXXU4ZXKZ`).
- **crDroid** — за нативную Android 15 вендорную базу для `lavender`.
- **OrangeFox Recovery** — за R12.0 (kernel 4.19) с `lptools`.
