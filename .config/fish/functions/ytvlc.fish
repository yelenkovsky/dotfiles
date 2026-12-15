function ytvlc --description 'Stream a YouTube video up to 1080p in mpv, with chapters (PgUp/PgDn)'
    mpv --ytdl-raw-options=format-sort=res:1080 $argv
end
