from django.utils.text import slugify

def custom_normalize_username(first_name, last_name):
    base = first_name if not last_name else f'{first_name} {last_name}'
    return slugify(base) # normaliza username com acentos, espaços ou caixa alta
