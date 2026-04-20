# ============================================================
# Stage 1: Build frontend assets (Vite + Tailwind CSS)
# ============================================================
FROM node:20-alpine AS node-builder

WORKDIR /app

# Copy package files first for layer caching
COPY package.json ./
RUN npm install

# Copy all source and build assets
COPY . .
RUN npm run build

# ============================================================
# Stage 2: PHP production image (PHP-FPM + Nginx)
# ============================================================
FROM php:8.2-fpm-alpine AS production

# Install system dependencies and Nginx
RUN apk add --no-cache \
    nginx \
    sqlite \
    sqlite-dev \
    curl \
    bash \
    && docker-php-ext-install \
        pdo_sqlite \
        bcmath

# Install Composer
COPY --from=composer:2.7 /usr/bin/composer /usr/bin/composer

WORKDIR /var/www/html

# Install PHP dependencies (no dev, optimized autoloader)
COPY composer.json composer.lock ./
RUN composer install \
    --no-dev \
    --optimize-autoloader \
    --no-interaction \
    --no-scripts

# Copy application files
COPY . .

# Copy built Vite assets from node-builder stage
COPY --from=node-builder /app/public/build ./public/build

# Set up .env from example (real values will come from Docker env vars)
RUN cp .env.example .env

# Create SQLite database file
RUN touch database/database.sqlite

# Clear dev bootstrap cache (will be regenerated at runtime without dev packages)
RUN rm -f bootstrap/cache/*.php

# Set correct permissions
RUN chown -R www-data:www-data /var/www/html \
    && chmod -R 775 /var/www/html/storage \
    && chmod -R 775 /var/www/html/bootstrap/cache \
    && chmod 664 /var/www/html/database/database.sqlite

# Copy Nginx configuration
COPY nginx.conf /etc/nginx/nginx.conf

# Copy and prepare entrypoint script
# tr -d strips Windows CRLF line endings (busybox sed doesn't support \r)
COPY entrypoint.sh /entrypoint.sh
RUN tr -d '\r' < /entrypoint.sh > /tmp/ep.sh \
    && mv /tmp/ep.sh /entrypoint.sh \
    && chmod +x /entrypoint.sh

EXPOSE 80

# Use explicit /bin/sh to bypass shebang parsing (extra safety for CRLF)
ENTRYPOINT ["/bin/sh", "/entrypoint.sh"]
