function ytd --description 'Download YouTube video(s) up to 1080p into ~/Videos, with chapters'
    # res = smaller side, so 1080 also caps Shorts at 1080x1920 instead of 608x1080
    yt-dlp -S "res:1080" --embed-chapters --embed-metadata -P ~/Videos $argv
end
