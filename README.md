# docker-php-drupal

Images with PHP and Apache for running Drupal sites, published on Docker Hub as
[`grahamgilchrist/php-drupal`](https://hub.docker.com/r/grahamgilchrist/php-drupal).

| Tag | For |
|---|---|
| `drupal-11-php-8.5` | Drupal 11 |
| `drupal-11-php-8.5-dev` | Drupal 11, plus tools for development and building |
| `8.3`, `latest` | Older images, PHP 8.3 |
| `7.1`, `7.0`, `5.6` | Older images for Drupal 6 and 7. No longer updated |

## Background
Repo structure is based on the same version folder convention as official docker hub repos (e.g. python: https://github.com/docker-library/python)

# Older images with docker compose:
`docker-compose.yaml`:
```
drupal:
  image: grahamgilchrist/php-drupal:7.1
  volumes:
    - ./project:/var/www/html
  links:
    - db
  ports:
    - "8000:80"  
```
* `docker-compose up drupal`

# Drupal 11

PHP 8.5 and Apache on Debian 13, with the PHP extensions and settings that Drupal 11
needs. The images contain no Drupal code. The `-dev` image adds Composer, Git, `patch`,
`unzip` and the MariaDB client.

Your project goes in `/var/www/html`, in Drupal's usual layout: `web/` is what Apache
serves, with `vendor/` beside it.

```yaml
services:
  web:
    image: grahamgilchrist/php-drupal:drupal-11-php-8.5
    user: "1000"            # your user id, so that files Drupal writes are yours
    volumes:
      - ./:/var/www/html
    ports:
      - "8080:80"
    depends_on: [db]

  # docker compose run --rm composer install
  composer:
    image: grahamgilchrist/php-drupal:drupal-11-php-8.5-dev
    user: "1000"
    entrypoint: [composer]
    environment:
      HOME: /tmp
    volumes:
      - ./:/var/www/html
    profiles: [tools]

  db:
    image: mariadb:11.8
    command: --transaction-isolation=READ-COMMITTED
    environment:
      MARIADB_ROOT_PASSWORD: change-me
      MARIADB_DATABASE: drupal
    volumes:
      - db:/var/lib/mysql

volumes:
  db:
```

**On a server**, leave out `user`: Apache then starts as root and serves pages as
`www-data`, which must be able to write to `web/sites/default/files`.

**PHP settings** are in [drupal.ini](drupal-11-php-8.5/drupal.ini). To change some, add
your own file, for example `/usr/local/etc/php/conf.d/zz-project.ini`.

**Dated tags.** Each build is also published under its date, for example
`drupal-11-php-8.5-20261228` and `drupal-11-php-8.5-dev-20261228`. A dated tag never
changes, so use one if you want to choose when to take updates.

## Building and publishing

GitHub Actions builds, tests and publishes both images when `drupal-11-php-8.5/` changes
on `master`, and on the 3rd of each month to pick up fixes to PHP 8.5 and Debian 13. It
never moves to another PHP or Debian version: that means a new folder, or a new `FROM`
line. The workflow can also be started by hand from the Actions tab.

It needs two secrets in the GitHub repository: `DOCKERHUB_USERNAME`, and
`DOCKERHUB_TOKEN`, a Docker Hub access token that can read and write.

GitHub pauses monthly runs after 60 days without a commit, and emails first. To resume,
open the workflow in the Actions tab and press "Enable workflow".

To build and test on your own computer:

```sh
cd drupal-11-php-8.5
docker build --target runtime -t php-drupal:test .
docker build --target dev -t php-drupal:test-dev .
./test.sh php-drupal:test php-drupal:test-dev
```
