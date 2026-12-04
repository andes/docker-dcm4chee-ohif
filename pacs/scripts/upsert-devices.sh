#!/bin/sh
# Upsert idempotente de devices DICOM (modalidades) declarados en un LDIF.
# Corre dentro del container ldap. Crea entries que faltan y reemplaza solo los
# atributos declarados si difieren; nunca borra devices ni atributos extra, y
# los atributos no declarados (p.ej. los que agrega la UI) no fuerzan un MOD.
# Exit 0 = sin cambios; exit 10 = hubo cambios (el caller recarga el archive).
set -u

FILE="${1:-/tmp/devices.ldif}"
BASE="cn=Devices,cn=DICOM Configuration,dc=dcm4che,dc=org"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
printf '%s' "${LDAP_ROOTPASS:?LDAP_ROOTPASS requerido}" > "$TMP/pw"
chmod 600 "$TMP/pw"
AUTH="-x -y $TMP/pw -D cn=admin,dc=dcm4che,dc=org -H ldap://localhost:389"

i=0
until ldapsearch $AUTH -b "$BASE" -s base dn >/dev/null 2>&1; do
	i=$((i + 1))
	if [ "$i" -gt 24 ]; then
		echo "LDAP no responde en $BASE" >&2
		exit 1
	fi
	sleep 5
done

# Desplegar líneas plegadas (continuación = empieza con espacio).
unfold() {
	awk 'BEGIN{ORS=""}
		/^ /{sub(/^ /,""); printf "%s",$0; next}
		{if(NR>1) printf "\n"; printf "%s",$0}
		END{printf "\n"}' "$1"
}

unfold "$FILE" > "$TMP/all.ldif"
awk -v dir="$TMP" 'BEGIN{RS="";ORS=""}
	NF{n++; print $0 "\n\n" > (dir "/e" n ".ldif")}' "$TMP/all.ldif"

# Orden numérico (e1, e2, ... e10): el glob e*.ldif ordena como texto
# (e1, e10, e11, ..., e2) y un AE/conexión se procesaba antes que su device.
changed=0
n=1
while [ -f "$TMP/e$n.ldif" ]; do
	e="$TMP/e$n.ldif"
	n=$((n + 1))
	dn=$(sed -n 's/^dn: //p' "$e" | head -n1)
	[ -n "$dn" ] || continue

	if ! ldapsearch $AUTH -b "$dn" -s base dn >/dev/null 2>&1; then
		echo "ADD $dn"
		ldapadd $AUTH -f "$e" || exit 1
		changed=1
		continue
	fi

	# Comparar solo atributos declarados (sin dn/objectClass), ordenados.
	grep -E '^[A-Za-z]' "$e" | grep -Ev '^(dn|objectClass):' | sort > "$TMP/want"
	ldapsearch $AUTH -LLL -o ldif-wrap=no -b "$dn" -s base 2>/dev/null \
		| grep -E '^[A-Za-z]' | grep -Ev '^(dn|objectClass):' \
		| awk -F: 'NR==FNR{want[$1]; next} $1 in want' "$TMP/want" - \
		| sort > "$TMP/have"
	if [ "$(cat "$TMP/want")" = "$(cat "$TMP/have")" ]; then
		echo "OK  $dn"
		continue
	fi

	echo "MOD $dn"
	{
		echo "dn: $dn"
		echo "changetype: modify"
		grep -E '^[A-Za-z]' "$e" | grep -Ev '^(dn|objectClass):' | awk '
			{attr=$0; sub(/:.*/,"",attr)
			 if(attr!=prev){if(prev!="") print "-"; print "replace: " attr; prev=attr}
			 print}
			END{if(prev!="") print "-"}'
	} > "$TMP/mod.ldif"
	ldapmodify $AUTH -f "$TMP/mod.ldif" || exit 1
	changed=1
done

if [ "$changed" -eq 1 ]; then
	exit 10
fi
exit 0
