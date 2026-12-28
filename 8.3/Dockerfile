FROM php:8.3-apache

# Install modules
RUN apt-get update && \
    apt-get install -y \
        libfreetype6-dev \
        libjpeg62-turbo-dev \
        libmcrypt-dev \
        libpng-dev \
        libonig-dev \
    && docker-php-ext-install iconv pdo_mysql mbstring \
    && docker-php-ext-configure gd --enable-gd --with-freetype --with-jpeg \
    && docker-php-ext-install gd

RUN a2enmod rewrite

WORKDIR /var/www/html
