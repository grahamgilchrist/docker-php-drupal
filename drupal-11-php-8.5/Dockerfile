# PHP 8.5 and Apache on Debian 13, set up for Drupal 11. Contains no Drupal code.
#
#   --target runtime   for running a site
#   --target dev       the same, plus tools for developing and building one

FROM php:8.5-apache-trixie AS runtime

# Fixed, so that a rebuild only brings in fixes to PHP 8.5 and Debian 13.
ARG APCU_VERSION=5.2.0

# The -dev packages are only needed to compile the extensions. Afterwards, keep
# the libraries that the extensions use and remove the rest.
RUN set -eux; \
    kept="$(apt-mark showmanual)"; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        libavif-dev \
        libfreetype-dev \
        libicu-dev \
        libjpeg62-turbo-dev \
        libpng-dev \
        libwebp-dev \
        libzip-dev \
    ; \
    docker-php-ext-configure gd --with-avif --with-freetype --with-jpeg --with-webp; \
    docker-php-ext-install -j"$(nproc)" gd intl pdo_mysql zip; \
    pecl install "apcu-${APCU_VERSION}"; \
    docker-php-ext-enable apcu; \
    apt-mark auto '.*' > /dev/null; \
    apt-mark manual $kept > /dev/null; \
    find "$(php-config --extension-dir)" -name '*.so' -exec ldd '{}' ';' \
        | awk '/=>/ { so = $(NF-1); if (index(so, "/usr/local/") == 1) { next }; gsub("^/(usr/)?", "", so); printf "*%s\n", so }' \
        | sort -u \
        | xargs -r dpkg-query --search \
        | cut -d: -f1 \
        | sort -u \
        | xargs -r apt-mark manual > /dev/null; \
    apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false; \
    rm -rf /var/lib/apt/lists/* /tmp/pear; \
    ! php -m 2>&1 | grep -i warning

RUN a2enmod expires headers rewrite \
    && cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"

COPY drupal.ini "$PHP_INI_DIR/conf.d/drupal.ini"
COPY vhost.conf /etc/apache2/sites-available/000-default.conf

# Lets "drush" be run by name when the project has it.
ENV PATH="/var/www/html/vendor/bin:${PATH}"
WORKDIR /var/www/html


FROM runtime AS dev

# git, patch and unzip are used by Composer; mariadb-client by Drush.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        git \
        mariadb-client \
        patch \
        unzip \
    && rm -rf /var/lib/apt/lists/*

COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer
