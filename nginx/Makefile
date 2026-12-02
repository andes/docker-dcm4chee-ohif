include *.env

GENERATED = conf/viewer-conf.js conf/viewer-conf-new.js conf/conf.d/default.conf \
	conf/sites-enabled/auth conf/sites-enabled/pacs conf/sites-enabled/visor2

# Docker crea como directorio el origen de un bind mount que no existe. Pasa si
# nginx se reinicia (restart: always) justo después de que el deploy borró los
# generados (rsync --delete): ahí `> conf/viewer-conf.js` falla con "Is a
# directory". Solo se borran los que son directorio; los archivos se pisan en el
# lugar (mismo inodo) para que un contenedor corriendo vea el cambio.
configure:
	for f in $(GENERATED); do if [ -d "$$f" ]; then echo "rm -rf $$f (directorio creado por docker)"; rm -rf "$$f"; fi; done
	mkdir -p conf/conf.d
	sed 's/<docker-host>/${ARCHIVE_HOST}/g;s/<aet>/${AE_TITLE}/g' templates/viewer-conf.js.template > conf/viewer-conf.js;
	sed 's/<docker-host>/${ARCHIVE_HOST}/g;s/<aet>/${AE_TITLE}/g' templates/viewer-conf-new.js.template > conf/viewer-conf-new.js;
	mkdir -p conf/sites-enabled
	sed 's/<pacs-host>/${PACS_HOST}/g;s/<docker-host>/${ARCHIVE_HOST}/g' templates/sites-enabled/auth > conf/sites-enabled/auth;
	sed 's/<pacs-host>/${PACS_HOST}/g;s/<docker-host>/${ARCHIVE_HOST}/g' templates/sites-enabled/pacs > conf/sites-enabled/pacs;
	sed 's/<pacs-host>/${PACS_HOST}/g;s/<docker-host>/${ARCHIVE_HOST}/g' templates/sites-enabled/visor2 > conf/sites-enabled/visor2;
	sed 's/<docker-host>/${ARCHIVE_HOST}/g' templates/default.conf.template > conf/conf.d/default.conf;

run:
	docker compose -p nginx-ohif up -d

stop:
	docker compose -p nginx-ohif stop

start:
	docker compose -p nginx-ohif start

restart:
	make stop
	make start

delete:
	docker compose -p nginx-ohif down

all: 
	make configure
	make run
