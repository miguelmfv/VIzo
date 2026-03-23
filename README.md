# Sistema completo Mobile de Reconhecimento Facial e Análise de Rosto 

Aplicação em desenvolvimento para o Trabalho de Conclusão de Curso (TCC) para minha atual Instituição de Ensino, o IFRS. 

### Objetivo:

O objetivo desse sistema é realizar uma recomendação de uma armação de óculos (frame) para o usuário da aplicação. 

A forma como isso será implemtada é através da análise de uma foto tirada do rosto de uma pessoa. Com isso algumas informações base serão enviadas para um backend onde será feito uma análise dessas métricas faciais. O resultado da análise será retornada ao usuário atravéz de uma recomendação feita com IA.

---

### Stack:

*Front-end*: Dart + Flutter

*Back-end + Infra*: Django Rest / todo


### Como rodar:

##### Backend:

``` bash
docker build -t backend-image:1.0 .

```

``` bash
docker run -it --name >NOME DO CONTAINER< -p 8000:8000 backend-image:1.0

```
