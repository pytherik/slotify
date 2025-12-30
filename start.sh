#!/bin/bash
# start.sh

echo "🎵 Starting Slotify..."
echo ""

# Check if Docker is running
if ! docker info > /dev/null 2>&1; then
    echo "❌ Docker is not running. Please start Docker first."
    exit 1
fi

# Start Docker containers
echo "📦 Starting MariaDB and Adminer..."
docker compose up -d

# Wait for database to be ready
echo "⏳ Waiting for database to initialize..."
sleep 5

# Check database connection (einfacherer Check)
until docker exec slotify_db mariadb -uroot -proot -e "SELECT 1" >/dev/null 2>&1; do
    echo "   Still waiting for database..."
    sleep 2
done

echo "✅ Database is ready!"
echo ""
echo "🌐 Services:"
echo "   - Slotify:  http://localhost:8000"
echo "   - Adminer:  http://localhost:8080"
echo ""
echo "🚀 Starting PHP development server..."
echo "   Press Ctrl+C to stop"
echo ""
php -S localhost:8000