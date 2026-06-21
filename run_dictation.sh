#!/bin/bash

# Change directory to where the script and HTML file are located
cd "$(dirname "$0")" || exit

# Use a file lock (file descriptor 200) to ensure only one instance runs at a time.
# If another instance is running, this script will signal it to close and paste.
exec 200<"$0"
if ! flock -n 200; then
    # Already running. Check if we should toggle (debounce to prevent key-repeat issues).
    if [ -f "server_start_time.txt" ]; then
        START_TIME=$(cat server_start_time.txt 2>/dev/null || echo 0)
        CURRENT_TIME=$(date +%s)
        if [ $((CURRENT_TIME - START_TIME)) -lt 2 ]; then
            # Too soon to toggle (key repeat). Exit silently.
            exit 0
        fi
    fi

    # Tell the first instance to close.
    for i in {1..20}; do
        if [ -f "server_port.txt" ]; then
            PORT=$(cat server_port.txt 2>/dev/null)
            if curl -m 1 -s "http://localhost:${PORT}/status" > /dev/null 2>&1; then
                touch force_close.txt
                exit 0
            fi
        fi
        sleep 0.1
    done
    exit 1
fi

# Record the start time for debouncing
date +%s > server_start_time.txt

# Create a temporary profile directory for Chrome
PROFILE_DIR=$(mktemp -d)

# Clean up any leftover files from previous runs
rm -f dictation_result.txt
rm -f server_error.log
rm -f server_port.txt
rm -f force_close.txt

# Create a custom Python server script that handles GET/POST and exits
cat << 'EOF' > custom_server.py
import http.server
import socketserver
import os

class Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        try:
            if self.path == '/status':
                self.send_response(200)
                self.send_header('Content-Type', 'text/plain')
                self.end_headers()
                if os.path.exists('force_close.txt'):
                    self.wfile.write(b'CLOSE_NOW')
                else:
                    self.wfile.write(b'KEEP_RUNNING')
                self.wfile.flush()
                return
            elif self.path == '/close':
                self.send_response(200)
                self.end_headers()
                self.wfile.flush()
                # Write empty file if closed without text
                open('dictation_result.txt', 'w', encoding='utf-8').write('')
                os._exit(0)
            return super().do_GET()
        except Exception:
            pass

    def do_POST(self):
        try:
            if self.path.startswith('/close'):
                do_enter = 'enter=1' in self.path
                content_length = int(self.headers.get('Content-Length', 0))
                post_data = self.rfile.read(content_length) if content_length > 0 else b''
                # Write dictated text to file safely
                with open('dictation_result.txt', 'w', encoding='utf-8') as f:
                    f.write(post_data.decode('utf-8', errors='ignore'))
                
                if do_enter:
                    open('dictation_enter.flag', 'w').close()
                    
                self.send_response(200)
                self.end_headers()
                self.wfile.flush()
                os._exit(0)
        except Exception as e:
            with open('server_error.log', 'w') as f:
                f.write(str(e))
            os._exit(1)

    def log_message(self, format, *args):
        pass # Suppress logging

# Find an available port starting from 8888
port = 8888
socketserver.TCPServer.allow_reuse_address = True
while port < 8900:
    try:
        with socketserver.TCPServer(("", port), Handler) as httpd:
            # We must write the port out so Bash knows which port to use for Chrome
            with open('server_port.txt', 'w') as f:
                f.write(str(port))
            httpd.serve_forever()
    except Exception:
        port += 1
EOF

# Start the custom server
python3 custom_server.py 200>&- &
SERVER_PID=$!

# Wait for the server to write its port file (poll very quickly for low latency)
for i in {1..50}; do
    if [ -f "server_port.txt" ]; then
        break
    fi
    sleep 0.02
done
PORT=$(cat server_port.txt 2>/dev/null || echo "8888")

# Background process to force window to be always on top AND focus it
(
    # Rapidly poll for the window to appear so we can focus it instantly (saves ~1.5s delay)
    for i in {1..50}; do
        if wmctrl -l | grep -q "הכתבה קולית"; then
            wmctrl -a "הכתבה קולית"
            wmctrl -r "הכתבה קולית" -b add,above
            break
        fi
        sleep 0.05
    done
) 200>&- &

# Launch Chrome stripped down for maximum startup speed
google-chrome --app="http://localhost:${PORT}/dictation_bubble.html" \
              --use-fake-ui-for-media-stream \
              --no-first-run \
              --no-default-browser-check \
              --disable-extensions \
              --disable-sync \
              --disable-background-networking \
              --disable-default-apps \
              --user-data-dir="$PROFILE_DIR" \
              --window-size=450,150 \
              --ozone-platform=x11 200>&- &
CHROME_PID=$!

# Wait for EITHER the window to close manually OR the server to exit
wait -n $SERVER_PID $CHROME_PID

# Kill whichever process is still running
kill $SERVER_PID 2>/dev/null
kill $CHROME_PID 2>/dev/null

# Read result and copy to clipboard from Bash, bypassing browser limitations
if [ -f "dictation_result.txt" ]; then
    TEXT=$(cat dictation_result.txt)
    if [ -n "$TEXT" ] && [ "$TEXT" != " " ]; then
        if command -v wl-copy &> /dev/null; then
            wl-copy 200>&- < dictation_result.txt
        elif command -v xclip &> /dev/null; then
            xclip -selection clipboard 200>&- < dictation_result.txt
        fi
        
        # Sleep a tiny bit to allow natural OS window focus to return to the previous app
        sleep 0.2

        # Paste the clipboard text
        ydotool key ctrl+v
        
        # If enter flag is set, press Enter
        if [ -f "dictation_enter.flag" ]; then
            sleep 0.1
            ydotool key enter
        fi
    fi
fi

# Clean up
rm -f custom_server.py
rm -f dictation_result.txt
rm -f server_port.txt
rm -f server_error.log
rm -f force_close.txt
rm -f server_start_time.txt
rm -f dictation_enter.flag
rm -rf "$PROFILE_DIR"
