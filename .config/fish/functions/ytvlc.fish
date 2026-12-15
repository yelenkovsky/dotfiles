function ytvlc
     yt-dlp -q -f "bv*[height<=1080]+ba/b" -o - $argv[1] | vlc - ; 
end
