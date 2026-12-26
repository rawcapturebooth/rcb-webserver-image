# Laufzeit-Abbild fuer den RAWCaptureBooth Selfhosted-Webserver.
#
# Diese Datei ist die massgebliche Fassung. Im Repository des Webservers liegt
# unter 'Docker-Image/Dockerfile' eine Kopie, die dem Auslieferungspaket
# beiliegt, damit ein Betreiber ohne Zugang zur Registry selbst bauen kann.
# Aenderungen gehoeren zuerst hierher.
#
# Bewusst enthaelt das Abbild keinen Anwendungscode: Der Auftritt wird zur
# Laufzeit eingehaengt. Deshalb kann es oeffentlich stehen.

# PHP 8.5 bekommt Sicherheitsupdates bis Ende 2029 (8.2 nur bis Ende 2026).
# Vor einem Wechsel laufen die Pruefungen des Webservers im neuen Abbild durch -
# auch die aelterer Fassungen, denn 'latest' holen sich auch Anlagen ohne Update.
FROM php:8.5-apache

# uploads.ini vorab kopieren (wie im Original-Image)
COPY uploads.ini /usr/local/etc/php/conf.d/uploads.ini

# Meldungen von PHP gehoeren ins Protokoll des Containers, nie in eine Antwort:
# Die Fotobox liest JSON, ein Hinweis davor macht es unlesbar. Eigene Datei und
# nicht uploads.ini, weil manche Anlagen dort ihre eigene einhaengen.
RUN printf '%s\n' \
        'display_errors = Off' \
        'log_errors = On' \
        'error_reporting = E_ALL & ~E_DEPRECATED' \
        > /usr/local/etc/php/conf.d/rcb-meldungen.ini

# Original-Build-Schritte (rekonstruiert aus `docker history` des bestehenden
# fotobox-bilder:1.0) plus pdo_mysql/mysqli fuer MariaDB/MySQL-Anbindung.
RUN apt-get update && apt-get install -y \
        libzip-dev \
        zip \
        libpng-dev \
        libjpeg-dev \
        libgif-dev \
        libwebp-dev \
        default-mysql-client \
    --no-install-recommends && \
    # WebP gehoert dazu, seit die Fotobox Animationen auch als WebP
    # ausliefern kann. Ohne diese Option kann GD solche Dateien nicht
    # oeffnen, ein unbewegtes WebP bekaeme kein Vorschaubild - und ohne
    # Vorschaubild keine Bildangaben, weshalb die Galerie die Aufnahme
    # wortlos ueberspraenge.
    docker-php-ext-configure gd --with-jpeg --with-webp && \
    docker-php-ext-install -j$(nproc) gd zip pdo_mysql mysqli && \
    a2enmod rewrite && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Die Regeln fuer das Webverzeichnis gehoeren in die Serverkonfiguration,
# nicht in die .htaccess: 'Options' ist auf gemietetem Webspace fast ueberall
# gesperrt und wuerde dort jede Seite mit einem Fehler 500 beantworten. Die
# .htaccess im Auftritt kommt deshalb ohne aus - hier, wo der Server uns
# gehoert, steht die Angabe richtig.
#
#   -Indexes         Keine Verzeichnislisten.
#   +FollowSymLinks  Voreinstellung des Grundbildes, bleibt erhalten.
#   AllowOverride    Die .htaccess-Dateien des Auftritts sollen greifen; sie
#                    sperren /uploads/ und die Zugangsdaten.
RUN printf '%s\n' \
        '<Directory /var/www/html>' \
        '    Options -Indexes +FollowSymLinks' \
        '    AllowOverride All' \
        '    Require all granted' \
        '</Directory>' \
        > /etc/apache2/conf-available/rcb.conf && \
    a2enconf rcb

WORKDIR /var/www/html

# Startskript: setzt die Rechte am eingehaengten Auftritt, wenn der Webserver
# dort nicht schreiben darf, und startet dann wie das Grundbild. Beschreibung
# im Skript selbst. Das 'sed' entfernt Windows-Zeilenenden, falls die Datei
# auf einem Windows-Rechner ausgecheckt und von dort gebaut wird.
COPY rcb-start /usr/local/bin/rcb-start
RUN sed -i 's/\r$//' /usr/local/bin/rcb-start && chmod 755 /usr/local/bin/rcb-start
ENTRYPOINT ["rcb-start"]
CMD ["apache2-foreground"]
