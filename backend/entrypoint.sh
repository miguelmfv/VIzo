#!/bin/sh

set -e

echo "======================================"
echo " Iniciando Vizo Backend"
echo "======================================"

echo "Aplicando migrations..."
python manage.py migrate

echo "Verificando usuário administrador..."

python manage.py shell <<'PY'
import os
from django.contrib.auth import get_user_model

User = get_user_model()

email = os.getenv("DJANGO_ADMIN_USERNAME", "admin@vizo.local")
first_name = os.getenv("DJANGO_ADMIN_FIRST_NAME", )
last_name = os.getenv("DJANGO_ADMIN_LAST_NAME", )
password = os.getenv("DJANGO_ADMIN_PASSWORD")

if not password:
    print("DJANGO_ADMIN_PASSWORD não configurada.")
else:
    if not User.objects.filter(email=email).exists():
        User.objects.create_superuser(
            email=email,
            first_name=first_name,
            last_name=last_name,
            password=password
        )
        print(f"Superusuário '{first_name}' criado.")
    else:
        print(f"Superusuário '{first_name}' já existe.")
PY

echo "Criando arquivos estáticos"

python manage.py collectstatic --noinput

echo "Iniciando servidor Django..."

if [ "$#" -gt 0 ]; then
  exec "$@"
else
  exec python manage.py runserver 0.0.0.0:8000
fi