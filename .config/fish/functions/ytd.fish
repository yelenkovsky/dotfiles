function ytd --description 'Download YouTube video(s) up to 1080p into ~/Videos, with chapters'
    # res = smaller side, so 1080 also caps Shorts at 1080x1920 instead of 608x1080
    # -N 4: fetch 4 fragments of each video at once; YouTube throttles single connections
    yt-dlp -N 4 -S "res:1080" --embed-chapters --embed-metadata -P ~/Videos $argv
end
