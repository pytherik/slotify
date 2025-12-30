#!/bin/bash
# Slotify - Global control script

SLOTIFY_DIR="C:\Users\erik-\eb-dev\repos\slotify"

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Function to show usage
show_usage() {
    echo -e "${BLUE}🎵 Slotify Control Script${NC}"
    echo ""
    echo "Usage: slotify [command]"
    echo ""
    echo "Commands:"
    echo "  start         Start Slotify (Docker + PHP server)"
    echo "  stop          Stop all Slotify services"
    echo "  restart       Restart all services"
    echo "  status        Show status of all services"
    echo "  logs          Show Docker logs"
    echo "  db            Open database shell"
    echo "  adminer       Open Adminer in browser"
    echo "  open          Open Slotify in browser"
    echo "  fill          Fill database with music files"
    echo "  reset         Reset database (clear all data)"
    echo "  test          Run PHPUnit tests in Docker container"
    echo "  help          Show this help"
    echo ""
}

# Function to check if Docker is running
check_docker() {
    if ! docker info > /dev/null 2>&1; then
        echo -e "${RED}❌ Docker is not running. Please start Docker first.${NC}"
        exit 1
    fi
}

# Function to start services
start_services() {
    echo -e "${GREEN}🎵 Starting Slotify...${NC}"
    echo ""
    
    check_docker
    
    cd "$SLOTIFY_DIR" || exit 1
    
    echo "📦 Starting MariaDB and Adminer..."
    docker compose up -d
    
    echo "⏳ Waiting for database to initialize..."
    sleep 5
    
    until docker exec slotify_db mariadb -uroot -proot -e "SELECT 1" >/dev/null 2>&1; do
        echo "   Still waiting for database..."
        sleep 2
    done
    
    echo -e "${GREEN}✅ Database is ready!${NC}"
    echo ""
    echo -e "${YELLOW}🚀 Starting PHP development server in background...${NC}"

    # PHP Server im Hintergrund starten
    nohup php -S localhost:8000 -t "$SLOTIFY_DIR" > /tmp/slotify-php.log 2>&1 &
    PHP_PID=$!
    echo $PHP_PID > /tmp/slotify-php.pid

    sleep 1

    if ps -p $PHP_PID > /dev/null; then
        echo -e "${GREEN}✅ PHP Server started (PID: $PHP_PID)${NC}"
    else
        echo -e "${RED}❌ Failed to start PHP server${NC}"
        exit 1
    fi

    echo ""
    echo -e "${BLUE}🌐 Services:${NC}"
    echo "   - Slotify:  http://localhost:8000"
    echo "   - Adminer:  http://localhost:8080"
    echo ""
    echo -e "${GREEN}✅ All services running!${NC}"
    echo "   Use 'slotify stop' to stop all services"
    echo "   Use 'slotify logs' to view PHP server logs"
}

# Function to stop services
stop_services() {
    echo -e "${YELLOW}🛑 Stopping Slotify...${NC}"
    cd "$SLOTIFY_DIR" || exit 1

    # Stop Docker containers
    docker compose down

    # Stop PHP server
    if [ -f /tmp/slotify-php.pid ]; then
        PHP_PID=$(cat /tmp/slotify-php.pid)
        if ps -p "$PHP_PID" > /dev/null 2>&1; then
            kill "$PHP_PID"
            echo "   Stopped PHP server (PID: $PHP_PID)"
        fi
        rm /tmp/slotify-php.pid
    else
        # Fallback: kill by process name
        pkill -f "php -S localhost:8000" 2>/dev/null
    fi

    echo -e "${GREEN}✅ All services stopped${NC}"
}

# Function to show status
show_status() {
    echo -e "${BLUE}📊 Slotify Status:${NC}"
    echo ""
    cd "$SLOTIFY_DIR" || exit 1
    docker compose ps
    echo ""
    if pgrep -f "php -S localhost:8000" > /dev/null; then
        echo -e "${GREEN}✓ PHP Server: Running${NC}"
    else
        echo -e "${RED}✗ PHP Server: Stopped${NC}"
    fi
}

# Function to show logs
show_logs() {
    echo -e "${BLUE}📋 Choose logs to view:${NC}"
    echo "  1) Docker logs (MariaDB + Adminer)"
    echo "  2) PHP server logs"
    echo "  3) Both (split screen)"
    read -p "Choice (1-3): " choice

    case $choice in
        1)
            cd "$SLOTIFY_DIR" || exit 1
            docker compose logs -f
            ;;
        2)
            if [ -f /tmp/slotify-php.log ]; then
                tail -f /tmp/slotify-php.log
            else
                echo -e "${RED}No PHP logs found${NC}"
            fi
            ;;
        3)
            cd "$SLOTIFY_DIR" || exit 1
            if command -v tmux > /dev/null; then
                tmux new-session \; \
                  send-keys 'docker compose logs -f' C-m \; \
                  split-window -v \; \
                  send-keys 'tail -f /tmp/slotify-php.log' C-m
            else
                echo -e "${YELLOW}tmux not found, showing PHP logs only${NC}"
                tail -f /tmp/slotify-php.log
            fi
            ;;
        *)
            echo "Invalid choice"
            ;;
    esac
}

# Function to open database shell
open_db_shell() {
    echo -e "${BLUE}💾 Opening database shell...${NC}"
    docker exec -it slotify_db mariadb -uroot -proot slotify
}

# Function to fill database
fill_database() {
    echo -e "${BLUE}📁 Filling database with music files...${NC}"
    cd "$SLOTIFY_DIR" || exit 1
    
    if [ -d "venv" ]; then
        # Check for Windows Scripts folder or Unix bin folder
        if [ -f "venv/Scripts/activate" ]; then
            source venv/Scripts/activate
        elif [ -f "venv/bin/activate" ]; then
            source venv/bin/activate
        fi

        python fill_sql.py

        # Deactivate if function exists (it should after sourcing)
        if command -v deactivate > /dev/null; then
            deactivate
        fi
    else
        echo -e "${YELLOW}No virtual environment found. Trying system python...${NC}"
        if command -v python3 > /dev/null; then
            python3 fill_sql.py
        else
            python fill_sql.py
        fi
    fi
}

# Function to reset database
reset_database() {
    echo -e "${YELLOW}⚠️  This will delete all data!${NC}"
    read -pr "Are you sure? (yes/no): " confirm
    
    if [ "$confirm" = "yes" ]; then
        echo -e "${BLUE}🗑️  Resetting database...${NC}"
        docker exec -i slotify_db mariadb -uroot -proot slotify << EOF
SET FOREIGN_KEY_CHECKS = 0;
TRUNCATE TABLE playlistSongs;
TRUNCATE TABLE playlists;
TRUNCATE TABLE songs;
TRUNCATE TABLE albums;
TRUNCATE TABLE artists;
TRUNCATE TABLE genres;
SET FOREIGN_KEY_CHECKS = 1;
EOF
        echo -e "${GREEN}✅ Database reset complete${NC}"
    else
        echo "Cancelled."
    fi
}

# Function to run tests
run_tests() {
    echo -e "${BLUE}🧪 Running PHPUnit tests...${NC}"
    cd "$SLOTIFY_DIR" || exit 1
    docker exec -it slotify_app composer install
    docker exec -it slotify_app ./vendor/bin/phpunit
}

# Function to open in browser
open_browser() {
    if command -v xdg-open > /dev/null; then
        xdg-open http://localhost:8000
    elif command -v open > /dev/null; then
        open http://localhost:8000
    else
        echo "Please open http://localhost:8000 in your browser"
    fi
}

# Function to open Adminer
open_adminer() {
    if command -v xdg-open > /dev/null; then
        xdg-open http://localhost:8080
    elif command -v open > /dev/null; then
        open http://localhost:8080
    else
        echo "Please open http://localhost:8080 in your browser"
    fi
}

# Main script logic
case "$1" in
    start)
        start_services
        ;;
    stop)
        stop_services
        ;;
    restart)
        stop_services
        sleep 2
        start_services
        ;;
    status)
        show_status
        ;;
    logs)
        show_logs
        ;;
    db)
        open_db_shell
        ;;
    adminer)
        open_adminer
        ;;
    open)
        open_browser
        ;;
    fill)
        fill_database
        ;;
    reset)
        reset_database
        ;;
    test)
        run_tests
        ;;
    help|--help|-h)
        show_usage
        ;;
    *)
        if [ -z "$1" ]; then
            show_usage
        else
            echo -e "${RED}Unknown command: $1${NC}"
            echo ""
            show_usage
            exit 1
        fi
        ;;
esac