# Time Busters Remaster

Финальный выпуск ремастера для Windows x64, сборка `7edfb45922e8`. Пройден до полной концовки и русских титров с 6010/6010 шестерёнок.

[Релиз Remaster и загрузки](https://github.com/MoondancerDW/Time-Busters-Godot-Public/releases/tag/remaster-final) · [Классический перенос R12](https://github.com/MoondancerDW/Time-Busters-Godot-Public/releases/tag/r12-final)

Распакуйте архив Windows x64 и запустите `Play-Remaster.cmd`. Для свободного осмотра локаций откройте `Play-Location-Viewer.cmd`.

## Исходники и моддинг

В `godot-accepted` находится проект Godot, в `native` — нативный код. Для полной пересборки скачайте приложенный к релизу `-Source.zip` со статическими библиотеками. Порядок подготовки инструментов описан в [RESTORE.md](RESTORE.md). Для ремастера запустите полную сборку следующих модулей из распакованного архива исходников.

```powershell
py -3 .\extras\rebuild_native.py --toolchain C:\Tools\llvm-mingw --output ..\remaster-native --build
```

[Руководство по ремастеру](README-Remaster.md) · [Примеры моддинга](extras/modkit-portable/README.md) · [Уведомления об авторстве](NOTICE.md)