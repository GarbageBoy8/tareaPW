#!/bin/sh
set -e

echo "========================================"
echo "  Starting Laravel Application"
echo "========================================"

# 1. Set APP_KEY if provided via environment
if [ -n "$APP_KEY" ]; then
    echo "[1/7] Setting APP_KEY from environment..."
    sed -i "s|APP_KEY=.*|APP_KEY=${APP_KEY}|" /var/www/html/.env
else
    echo "[1/7] Generating new APP_KEY..."
    php artisan key:generate --force
fi

# Set APP_URL if provided
if [ -n "$APP_URL" ]; then
    echo "      Setting APP_URL: $APP_URL"
    sed -i "s|APP_URL=.*|APP_URL=${APP_URL}|" /var/www/html/.env
fi

sed -i "s|APP_ENV=.*|APP_ENV=${APP_ENV:-production}|" /var/www/html/.env
sed -i "s|APP_DEBUG=.*|APP_DEBUG=${APP_DEBUG:-false}|" /var/www/html/.env

# 2. Clear compiled bootstrap cache (removes dev-only package references)
echo "[2/7] Clearing bootstrap cache..."
rm -f /var/www/html/bootstrap/cache/*.php

# 3. Regenerate package discovery (excludes dev packages)
echo "[3/7] Discovering packages..."
php artisan package:discover --ansi 2>/dev/null || true

# 4. Prepare SQLite database file
echo "[4/7] Preparing SQLite database..."
touch /var/www/html/database/database.sqlite
chown www-data:www-data /var/www/html/database/database.sqlite
chmod 664 /var/www/html/database/database.sqlite

# 5. Run database migrations
echo "[5/7] Running migrations..."
php artisan migrate --force

# 6. Cache configs and views
echo "[6/7] Caching configuration..."
php artisan storage:link --no-interaction 2>/dev/null || true
php artisan config:cache
php artisan route:cache
php artisan view:cache

# Fix permissions after artisan
chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache

# 7. Start PHP-FPM and Nginx
echo "[7/7] Starting PHP-FPM and Nginx..."

# Railway injects $PORT — Nginx must listen on that port
# Default to 80 for local Docker Compose
NGINX_PORT=${PORT:-80}
echo "      Nginx listening on port: $NGINX_PORT"
sed -i "s/listen 80;/listen ${NGINX_PORT};/" /etc/nginx/nginx.conf
php-fpm -D

echo "========================================"
echo "  Application ready on port 80"
echo "========================================"

exec nginx -g 'daemon off;'
