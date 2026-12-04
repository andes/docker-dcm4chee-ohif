include *.env

configure:
	echo "generating configuration files..."
	mkdir -p conf
	@echo "sed templates/andes.json.template > conf/andes.json (ANDES_SECRET oculto)"
	@sed 's/<andes-secret>/${ANDES_SECRET}/g' templates/andes.json.template > conf/andes.json;
	sed 's/<docker-host>/${ARCHIVE_HOST}/g' templates/ui.json.template > conf/ui.json;
	sed 's/<docker-host>/${ARCHIVE_HOST}/g' templates/ohif.json.template > conf/ohif.json;
	sed 's/<aet>/${AE_TITLE}/g' templates/dicom-dcm4chee-arc.properties.template > conf/dicom-dcm4chee-arc.properties;
	sed 's/<aet>/${AE_TITLE}/g' templates/weasis-pacs-connector.properties.template > conf/weasis-pacs-connector.properties;
	sed 's/<archive-name>/${ARCHIVE_DEVICE_NAME}/g' templates/weasis.ldif.template > conf/weasis.ldif;
	sed 's/<archive-name>/${ARCHIVE_DEVICE_NAME}/g' templates/mwl.ldif.template > conf/mwl.ldif;

run:
	make configure
	docker compose -p dcm4chee up -d
	make configure_devices
	make configure_db

stop:
	docker compose -p dcm4chee stop

start:
	docker compose -p dcm4chee start

restart:
	make stop
	make start

delete:
	docker compose -p dcm4chee down
	echo "deleting configuration files.."
	sudo rm -r conf/*
	echo "deleting archive and keycloak servers..."
	sudo sudo rm -rf /var/local/dcm4chee-arc/wildfly
	sudo rm -rf /var/local/dcm4chee-arc/keycloak

delete_all:
	docker compose -p dcm4chee down
	echo "deleting configuration files.."
	rm -r conf/*
	echo "this will delete all images and running servers..."
	sudo rm -rf /var/local/dcm4chee-arc

add_clients:
	echo "connecting to keycloak..."
	@echo "kcadm.sh config credentials --user ${KEYCLOAK_USER} (password oculta)"
	@docker exec keycloak kcadm.sh config credentials --server http://keycloak:8880/auth --realm master --user ${KEYCLOAK_USER} --password ${KEYCLOAK_PASSWORD};
	docker cp conf/ohif.json keycloak:ohif.json;
	echo "copying configuration files to container..."
	docker cp conf/andes.json keycloak:andes.json;
	docker cp conf/ui.json keycloak:ui.json;
	echo "creating clients..."
	docker exec keycloak bash -c  'kcadm.sh create clients -r dcm4che -f andes.json' || echo 'client exist';
	docker exec keycloak bash -c 'kcadm.sh create clients -r dcm4che -f ohif.json' || echo 'client exist';
	docker exec keycloak bash -c 'kcadm.sh create clients -r dcm4che -f ui.json' || echo 'client exist';
	docker exec keycloak bash -c 'kcadm.sh create roles -r dcm4che -s name=user' || echo 'role exist'
	docker exec keycloak bash -c 'kcadm.sh add-roles --uusername service-account-andes --rolename user -r dcm4che' || echo 'client role exists'

add_user:
	@echo "kcadm.sh config credentials --user ${KEYCLOAK_USER} (password oculta)"
	@docker exec keycloak kcadm.sh config credentials --server http://keycloak:8880/auth --realm master --user ${KEYCLOAK_USER} --password ${KEYCLOAK_PASSWORD};
	docker exec keycloak kcadm.sh create users -r dcm4che -s username=imagenes -s enabled=true;

deploy_weasis:
	echo "copying deployments inside container..."
	docker cp deployments/weasis-ext.war arc:weasis-ext.war
	docker cp deployments/weasis.war arc:weasis.war
	docker cp deployments/weasis-i18n.war arc:weasis-i18n.war
	docker cp deployments/weasis-pacs-connector.war arc:weasis-pacs-connector.war
	echo "deploying weasis applications..."
	docker exec arc jboss-cli.sh -Djavax.net.ssl.trustStore=/opt/wildfly/domain/configuration/https.store -c --controller=localhost:9990 --command="deploy --force weasis-pacs-connector.war"
	docker exec arc jboss-cli.sh -Djavax.net.ssl.trustStore=/opt/wildfly/domain/configuration/https.store -c --controller=localhost:9990 --command="deploy --force weasis-i18n.war"
	docker exec arc jboss-cli.sh -Djavax.net.ssl.trustStore=/opt/wildfly/domain/configuration/https.store -c --controller=localhost:9990 --command="deploy --force weasis-ext.war"
	docker exec arc jboss-cli.sh -Djavax.net.ssl.trustStore=/opt/wildfly/domain/configuration/https.store -c --controller=localhost:9990 --command="deploy --force weasis.war"
	echo "copying weasis configuration file to container"
	docker cp conf/weasis-pacs-connector.properties arc:/tmp/weasis-pacs-connector.properties
	docker cp conf/dicom-dcm4chee-arc.properties arc:/tmp/dicom-dcm4chee-arc.properties
	echo "changing configuration in weasis pacs connector deployment"
	docker exec arc jboss-cli.sh -Djavax.net.ssl.trustStore=/opt/wildfly/domain/configuration/https.store -c --controller=localhost:9990 --command="deployment-overlay remove --name=dcm4chee-arc" || true
	docker exec arc jboss-cli.sh -Djavax.net.ssl.trustStore=/opt/wildfly/domain/configuration/https.store -c --controller=localhost:9990 --command="deployment-overlay add --name=dcm4chee-arc --deployments=weasis-pacs-connector.war --content=WEB-INF/classes/weasis-pacs-connector.properties=/tmp/weasis-pacs-connector.properties,WEB-INF/classes/dicom-dcm4chee-arc.properties=/tmp/dicom-dcm4chee-arc.properties --redeploy-affected"
	echo "configuring permision for user to viewer.."
	docker cp conf/weasis.ldif ldap:weasis.ldif
	@echo "ldapmodify -f weasis.ldif (password oculta)"
	@docker exec ldap ldapmodify -x -w "${LDAP_ROOTPASS}" -D "cn=admin,dc=dcm4che,dc=org" -H ldap://localhost:389 -f weasis.ldif || true

configure_pacs:
	docker cp conf/mwl.ldif ldap:mwl.ldif
	@echo "ldapmodify -f mwl.ldif (password oculta)"
	@docker exec ldap ldapmodify -x -w "${LDAP_ROOTPASS}" -D "cn=admin,dc=dcm4che,dc=org" -H ldap://localhost:389 -f mwl.ldif || true

# Si los devices cambian (upsert sale con 10) se reinicia `arc` para que cargue
# la configuracion de LDAP. No hay "subsystem=dcm4chee-arc" en WildFly (es una
# aplicacion desplegada, no un subsistema): el reload por jboss-cli no existe.
# La alternativa sin corte es POST /dcm4chee-arc/rs/ctrl/reload, que en la imagen
# -secure exige un token de Keycloak. Que `arc` quede sano lo verifica el
# `check` del component `pacs` en catalog, no este target.
configure_devices:
	@if [ ! -f conf/devices.ldif ]; then \
		echo "sin conf/devices.ldif; nada que aplicar"; \
	elif ! docker ps --format '{{.Names}}' | grep -qx ldap; then \
		echo "container ldap no esta corriendo; omitiendo devices"; \
	else \
		docker cp conf/devices.ldif ldap:/tmp/devices.ldif && \
		docker cp scripts/upsert-devices.sh ldap:/tmp/upsert-devices.sh && \
		docker exec ldap sh /tmp/upsert-devices.sh; rc=$$?; \
		if [ $$rc -eq 10 ]; then \
			echo "devices modificados; reiniciando arc para que cargue la configuracion (breve corte del PACS)"; \
			docker restart arc || exit $$?; \
		elif [ $$rc -ne 0 ]; then \
			echo "upsert de devices fallo"; exit $$rc; \
		fi; \
	fi

# conf/mwl-shared.sql lo renderiza catalog y es idempotente: crea o reemplaza el
# trigger de MWL compartida, o lo borra si la instancia no lo declara.
configure_db:
	@if [ ! -f conf/mwl-shared.sql ]; then \
		echo "sin conf/mwl-shared.sql; nada que aplicar"; \
	else \
		i=0; \
		until docker exec db pg_isready -q -U "${POSTGRES_USER}" -d "${POSTGRES_DB}"; do \
			i=$$((i + 1)); \
			if [ $$i -gt 24 ]; then echo "db no responde"; exit 1; fi; \
			sleep 5; \
		done; \
		echo "psql -f conf/mwl-shared.sql (password oculta)"; \
		docker exec -i -e PGPASSWORD="${POSTGRES_PASSWORD}" db \
			psql -v ON_ERROR_STOP=1 -q -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" \
			< conf/mwl-shared.sql || { echo "aplicar conf/mwl-shared.sql fallo"; exit 1; }; \
	fi

log: 
	docker exec -it arc tail -f /opt/wildfly/standalone/log/server.log

all:
	make configure
	make run
	sleep 20
	make add_clients
	make deploy_weasis
	make configure_pacs

