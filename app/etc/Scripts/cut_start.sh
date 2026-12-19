#!/bin/bash
# Отрезает начало скачанного файла до таймкода из ссылки (&t=...).
# $1 - секунда начала, $2 - путь к готовому файлу (--exec after_move:... %(filepath)q)
#
# Замена --download-sections для YouTube: там отрезок качает ffmpeg одним
# длинным запросом, а googlevideo такой душит до ~200 КБ/с. Целиком через
# aria2c в 12 соединений выходит на порядок быстрее, а -c copy режет за секунды.
# Рез по ближайшему ключевому кадру до таймкода - начало может быть на пару
# секунд раньше, как и у --download-sections без --force-keyframes-at-cuts.
#
# Имя файла сохраняем (подмена на месте): по нему Downloader находит результат.
# Ненулевым кодом не завершаемся никогда: не вышло - отдаём ролик целиком.

start="$1"
file="$2"

if ! [[ "$start" =~ ^[0-9]+$ ]] || [ "$start" -eq 0 ] || [ -z "$file" ] || [ ! -f "$file" ]; then
    echo "[cut] нечего резать: $start $file"
    exit 0
fi

duration="$(ffprobe -v error -show_entries format=duration \
    -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null | cut -d. -f1)"
if [ -n "$duration" ] && [ "$duration" -le "$start" ] 2>/dev/null; then
    echo "[cut] таймкод $start с за концом ролика ($duration с), оставляю целиком"
    exit 0
fi

echo "[cut] вырезаю отрезок с $start с"

# Хвост без медиа-расширения - иначе FileHandler::listMedia() показал бы
# временный файл во вкладке на ближайшем опросе (см. ensure_mp4.sh). Поэтому
# контейнер задаём явно по расширению исходника.
ext="${file##*.}"
case "${ext,,}" in
    mp4|m4v|m4a|mov) fmt=mp4 ;;
    webm) fmt=webm ;;
    mkv) fmt=matroska ;;
    mp3) fmt=mp3 ;;
    opus|ogg) fmt=ogg ;;
    *) echo "[cut] формат .$ext не поддерживаю, оставляю целиком"; exit 0 ;;
esac
movflags=""
[ "$fmt" = mp4 ] && movflags="-movflags +faststart"

tmp="$file.cut"
# -map 0 - все дорожки и главы; -ss до -i - быстрый поиск по индексу
# shellcheck disable=SC2086
# movflags это набор аргументов или пусто
if ffmpeg -y -v warning -ss "$start" -i "$file" -map 0 -c copy $movflags -f "$fmt" "$tmp" </dev/null \
    && [ -s "$tmp" ]; then
    mv -f "$tmp" "$file"
    echo "[cut] готово"
else
    rm -f "$tmp"
    echo "[cut] вырезать не вышло, оставляю ролик целиком"
fi

exit 0
