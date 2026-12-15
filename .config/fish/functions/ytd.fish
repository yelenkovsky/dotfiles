function ytd --description 'Download YouTube video(s) up to 1080p into ~/Videos'
    yt-dlp -f "bv*[height<=1080]+ba/b" -P ~/Videos $argv
end
