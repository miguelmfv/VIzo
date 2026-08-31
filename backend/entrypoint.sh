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

username = os.getenv("DJANGO_ADMIN_USERNAME", "admin")
email = os.getenv("DJANGO_ADMIN_EMAIL", "admin@vizo.local")
password = os.getenv("DJANGO_ADMIN_PASSWORD")

if not password:
    print("DJANGO_ADMIN_PASSWORD não configurada.")
else:
    if not User.objects.filter(username=username).exists():
        User.objects.create_superuser(
            username=username,
            email=email,
            password=password
        )
        print(f"Superusuário '{username}' criado.")
    else:
        print(f"Superusuário '{username}' já existe.")
PY

echo "Iniciando servidor Django..."

exec python manage.py runserver 0.0.0.0:8000