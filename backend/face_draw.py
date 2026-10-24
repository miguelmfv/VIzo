import csv
import json
import tkinter as tk
from tkinter import ttk, filedialog, messagebox

import matplotlib.pyplot as plt


# ==========================================================
# DESENHADOR FACIAL 2D
# Aceita JSON de landmarks/contornos e CSV com oval_x0..35
# e oval_y0..35.
# ==========================================================

CORES = {
    "face": "#30343B",
    "leftEyebrowTop": "#8D6E63",
    "leftEyebrowBottom": "#8D6E63",
    "rightEyebrowTop": "#8D6E63",
    "rightEyebrowBottom": "#8D6E63",
    "leftEye": "#1976D2",
    "rightEye": "#1976D2",
    "upperLipTop": "#D32F2F",
    "upperLipBottom": "#EF5350",
    "lowerLipTop": "#E57373",
    "lowerLipBottom": "#C62828",
    "noseBridge": "#00897B",
    "noseBottom": "#00897B",
    "leftCheek": "#F9A825",
    "rightCheek": "#F9A825",
}

NOMES = {
    "face": "Contorno do rosto",
    "leftEyebrowTop": "Sobrancelha esquerda - superior",
    "leftEyebrowBottom": "Sobrancelha esquerda - inferior",
    "rightEyebrowTop": "Sobrancelha direita - superior",
    "rightEyebrowBottom": "Sobrancelha direita - inferior",
    "leftEye": "Olho esquerdo",
    "rightEye": "Olho direito",
    "upperLipTop": "Lábio superior",
    "upperLipBottom": "Lábio superior - inferior",
    "lowerLipTop": "Lábio inferior - superior",
    "lowerLipBottom": "Lábio inferior",
    "noseBridge": "Ponte do nariz",
    "noseBottom": "Base do nariz",
    "leftCheek": "Bochecha esquerda",
    "rightCheek": "Bochecha direita",
}

NOMES_LANDMARKS = {
    "bottomMouth": "Base da boca",
    "rightMouth": "Canto direito da boca",
    "leftMouth": "Canto esquerdo da boca",
    "rightEye": "Olho direito",
    "leftEye": "Olho esquerdo",
    "rightEar": "Orelha direita",
    "leftEar": "Orelha esquerda",
    "rightCheek": "Bochecha direita",
    "leftCheek": "Bochecha esquerda",
    "noseBase": "Base do nariz",
}


class DesenhadorRosto:
    def __init__(self, root):
        self.root = root
        self.root.title("Desenhador Facial 2D")
        self.root.geometry("1100x720")
        self.root.minsize(800, 500)

        self.dados = None
        self.registros_csv = []
        self.caminho_csv = None
        self.modo_arquivo = None
        self.figura_atual = None

        self.mostrar_pontos = tk.BooleanVar(value=True)
        self.mostrar_nomes = tk.BooleanVar(value=False)
        self.mostrar_landmarks = tk.BooleanVar(value=True)
        self.inverter_y = tk.BooleanVar(value=False)

        self.criar_interface()

    # ------------------------------------------------------
    # INTERFACE
    # ------------------------------------------------------

    def criar_interface(self):
        barra = ttk.Frame(self.root, padding=8)
        barra.pack(fill="x")

        ttk.Button(
            barra, text="Abrir JSON", command=self.abrir_json
        ).pack(side="left", padx=3)

        ttk.Button(
            barra, text="Abrir CSV", command=self.abrir_csv
        ).pack(side="left", padx=3)

        ttk.Button(
            barra, text="Desenhar / Atualizar",
            command=self.carregar_json_texto
        ).pack(side="left", padx=3)

        ttk.Button(
            barra, text="Plotar plano 2D", command=self.plotar
        ).pack(side="left", padx=3)

        ttk.Button(
            barra, text="Salvar imagem", command=self.salvar_png
        ).pack(side="left", padx=3)

        ttk.Button(
            barra, text="Limpar", command=self.limpar
        ).pack(side="left", padx=3)

        # Seletor de linha do CSV
        seletor = ttk.Frame(self.root, padding=(10, 0, 10, 7))
        seletor.pack(fill="x")

        ttk.Label(seletor, text="Registro CSV:").pack(side="left")

        self.seletor_registro = ttk.Combobox(
            seletor, state="readonly", width=18,
            values=("Nenhum CSV carregado",)
        )
        self.seletor_registro.pack(side="left", padx=6)
        self.seletor_registro.set("Nenhum CSV carregado")
        self.seletor_registro.bind(
            "<<ComboboxSelected>>", self.ao_selecionar_registro
        )

        self.info_csv = ttk.Label(
            seletor, text="Abra um CSV com colunas oval_x0..35 e oval_y0..35."
        )
        self.info_csv.pack(side="left", padx=8)

        opcoes = ttk.Frame(self.root, padding=(8, 0, 8, 8))
        opcoes.pack(fill="x")

        ttk.Checkbutton(
            opcoes, text="Mostrar pontos", variable=self.mostrar_pontos
        ).pack(side="left", padx=5)

        ttk.Checkbutton(
            opcoes, text="Mostrar nomes e coordenadas",
            variable=self.mostrar_nomes
        ).pack(side="left", padx=5)

        ttk.Checkbutton(
            opcoes, text="Mostrar landmarks",
            variable=self.mostrar_landmarks
        ).pack(side="left", padx=5)

        ttk.Checkbutton(
            opcoes, text="Eixo Y cartesiano (cresce para cima)",
            variable=self.inverter_y
        ).pack(side="left", padx=5)

        painel = ttk.Panedwindow(
            self.root, orient="horizontal"
        )
        painel.pack(fill="both", expand=True, padx=8, pady=5)

        esquerda = ttk.Frame(painel, padding=5)
        painel.add(esquerda, weight=1)

        ttk.Label(
            esquerda, text="JSON (opcional):"
        ).pack(anchor="w", pady=(0, 5))

        self.texto_json = tk.Text(
            esquerda, wrap="none", font=("Consolas", 9), undo=True
        )
        self.texto_json.pack(side="left", fill="both", expand=True)

        scroll = ttk.Scrollbar(
            esquerda, orient="vertical",
            command=self.texto_json.yview
        )
        scroll.pack(side="right", fill="y")
        self.texto_json.configure(yscrollcommand=scroll.set)

        direita = ttk.Frame(painel, padding=12)
        painel.add(direita, weight=1)

        ttk.Label(
            direita, text="Como utilizar",
            font=("Arial", 13, "bold")
        ).pack(anchor="w", pady=(0, 10))

        instrucoes = (
            "CSV:\n"
            "1. Clique em Abrir CSV e selecione o arquivo.\n"
            "2. O programa identificará as colunas oval_x0..35 "
            "e oval_y0..35.\n"
            "3. Se houver várias linhas, escolha o registro no seletor.\n"
            "4. Clique em Plotar plano 2D.\n\n"
            "JSON:\n"
            "1. Cole o JSON na caixa à esquerda ou clique em Abrir JSON.\n"
            "2. Clique em Desenhar / Atualizar.\n"
            "3. Clique em Plotar plano 2D.\n\n"
            "Use as opções para exibir pontos, coordenadas e landmarks. "
            "A imagem pode ser exportada em PNG, PDF ou SVG."
        )

        ttk.Label(
            direita, text=instrucoes, wraplength=350, justify="left"
        ).pack(anchor="nw")

        self.status = ttk.Label(
            self.root, text="Aguardando arquivo...", padding=6
        )
        self.status.pack(fill="x")

    # ------------------------------------------------------
    # CSV
    # ------------------------------------------------------

    def abrir_csv(self):
        caminho = filedialog.askopenfilename(
            title="Abrir arquivo CSV",
            filetypes=[("Arquivos CSV", "*.csv"), ("Todos os arquivos", "*.*")]
        )
        if not caminho:
            return

        try:
            # utf-8-sig remove eventual BOM. O sniff identifica vírgula,
            # ponto e vírgula ou tabulação como delimitador.
            with open(caminho, "r", encoding="utf-8-sig", newline="") as arquivo:
                amostra = arquivo.read(4096)
                arquivo.seek(0)

                try:
                    dialeto = csv.Sniffer().sniff(
                        amostra, delimiters=",;\t"
                    )
                except csv.Error:
                    dialeto = csv.excel

                leitor = csv.DictReader(arquivo, dialect=dialeto)

                if not leitor.fieldnames:
                    raise ValueError("O CSV não possui cabeçalho.")

                colunas = set(nome.strip() for nome in leitor.fieldnames)
                colunas_necessarias = {
                    coluna
                    for i in range(36)
                    for coluna in (f"oval_x{i}", f"oval_y{i}")
                }
                faltantes = sorted(colunas_necessarias - colunas)

                if faltantes:
                    exemplo = ", ".join(faltantes[:8])
                    if len(faltantes) > 8:
                        exemplo += ", ..."
                    raise ValueError(
                        "O CSV não contém todas as 72 colunas esperadas.\n"
                        f"Colunas ausentes: {exemplo}"
                    )

                registros = []
                for numero_linha, linha in enumerate(leitor, start=2):
                    # Normaliza espaços dos nomes das colunas.
                    linha = {
                        (chave.strip() if chave else chave): valor
                        for chave, valor in linha.items()
                    }

                    try:
                        pontos = []
                        for i in range(36):
                            valor_x = (linha.get(f"oval_x{i}") or "").strip()
                            valor_y = (linha.get(f"oval_y{i}") or "").strip()

                            if not valor_x or not valor_y:
                                raise ValueError(
                                    f"Coordenada vazia no ponto {i}."
                                )

                            x = float(valor_x.replace(",", "."))
                            y = float(valor_y.replace(",", "."))
                            pontos.append((x, y))

                        registros.append({
                            "linha_csv": numero_linha,
                            "pontos": pontos
                        })

                    except (ValueError, TypeError) as erro:
                        raise ValueError(
                            f"Erro na linha {numero_linha} do CSV: {erro}"
                        ) from erro

            if not registros:
                raise ValueError("O CSV não contém registros de dados.")

            self.registros_csv = registros
            self.caminho_csv = caminho
            self.modo_arquivo = "csv"
            self.dados = None

            opcoes = [
                f"Registro {i + 1} (linha {registro['linha_csv']})"
                for i, registro in enumerate(registros)
            ]
            self.seletor_registro.configure(values=opcoes)
            self.seletor_registro.current(0)

            nome_arquivo = caminho.replace("\\", "/").split("/")[-1]
            self.info_csv.config(
                text=f"{nome_arquivo} | {len(registros)} registro(s)"
            )
            self.status.config(
                text=(
                    f"CSV carregado | {len(registros)} registro(s) | "
                    "36 pontos por registro"
                )
            )

            self.texto_json.delete("1.0", "end")
            messagebox.showinfo(
                "CSV carregado",
                f"Arquivo carregado com sucesso!\n\n"
                f"Registros: {len(registros)}\n"
                f"Pontos por registro: 36\n\n"
                "Selecione o registro e clique em 'Plotar plano 2D'."
            )

        except Exception as erro:
            messagebox.showerror("Erro ao abrir CSV", str(erro))

    def ao_selecionar_registro(self, _evento=None):
        if self.modo_arquivo == "csv" and self.registros_csv:
            selecionado = self.seletor_registro.current()
            if selecionado >= 0:
                registro = self.registros_csv[selecionado]
                self.status.config(
                    text=(
                        f"Registro {selecionado + 1}/"
                        f"{len(self.registros_csv)} selecionado | "
                        f"Linha original: {registro['linha_csv']} | "
                        "36 pontos"
                    )
                )

    # ------------------------------------------------------
    # JSON
    # ------------------------------------------------------

    def extrair_json(self, texto):
        try:
            return json.loads(texto)
        except json.JSONDecodeError:
            pass

        inicio = texto.find("{")
        if inicio == -1:
            raise ValueError("Nenhum objeto JSON foi encontrado.")

        decodificador = json.JSONDecoder()
        try:
            dados, _ = decodificador.raw_decode(texto[inicio:])
        except json.JSONDecodeError as erro:
            raise ValueError(
                f"Não foi possível interpretar o JSON: {erro}"
            ) from erro

        return dados

    def carregar_json_texto(self):
        texto = self.texto_json.get("1.0", "end").strip()

        if not texto:
            messagebox.showwarning(
                "JSON vazio", "Cole o JSON na caixa à esquerda."
            )
            return

        try:
            dados = self.extrair_json(texto)

            if not isinstance(dados, dict):
                raise ValueError("O JSON precisa ser um objeto.")

            if not isinstance(dados.get("contours", {}), dict):
                raise ValueError(
                    "A propriedade 'contours' precisa ser um objeto."
                )

            if not isinstance(dados.get("landmarks", {}), dict):
                raise ValueError(
                    "A propriedade 'landmarks' precisa ser um objeto."
                )

            self.dados = dados
            self.modo_arquivo = "json"
            self.registros_csv = []
            self.caminho_csv = None

            self.seletor_registro.configure(
                values=("Não aplicável para JSON",)
            )
            self.seletor_registro.set("Não aplicável para JSON")
            self.info_csv.config(text="Modo JSON")

            n_contornos = len(dados.get("contours", {}))
            n_landmarks = len(dados.get("landmarks", {}))
            self.status.config(
                text=f"JSON carregado | {n_contornos} contornos | "
                     f"{n_landmarks} landmarks"
            )

            messagebox.showinfo(
                "Sucesso",
                "JSON carregado corretamente!\n\n"
                f"Contornos: {n_contornos}\n"
                f"Landmarks: {n_landmarks}\n\n"
                "Agora clique em 'Plotar plano 2D'."
            )

        except Exception as erro:
            messagebox.showerror("Erro ao ler JSON", str(erro))

    def abrir_json(self):
        caminho = filedialog.askopenfilename(
            title="Abrir JSON",
            filetypes=[
                ("JSON", "*.json"),
                ("Texto", "*.txt"),
                ("Todos os arquivos", "*.*")
            ]
        )
        if not caminho:
            return

        try:
            with open(caminho, "r", encoding="utf-8-sig") as arquivo:
                conteudo = arquivo.read()

            self.texto_json.delete("1.0", "end")
            self.texto_json.insert("1.0", conteudo)
            self.carregar_json_texto()

        except Exception as erro:
            messagebox.showerror("Erro ao abrir arquivo", str(erro))

    # ------------------------------------------------------
    # DESENHO
    # ------------------------------------------------------

    @staticmethod
    def ponto_valido(ponto):
        return (
                isinstance(ponto, (list, tuple))
                and len(ponto) >= 2
                and isinstance(ponto[0], (int, float))
                and isinstance(ponto[1], (int, float))
        )

    def desenhar_lista_pontos(self, ax, nome, pontos, cor, rotulo):
        pontos = [p for p in pontos if self.ponto_valido(p)]
        if not pontos:
            return 0

        xs = [p[0] for p in pontos]
        ys = [p[1] for p in pontos]

        ax.plot(
            xs, ys, color=cor, linewidth=1.7,
            label=rotulo, zorder=2
        )

        if self.mostrar_pontos.get():
            ax.scatter(xs, ys, color=cor, s=18, zorder=3)

        if self.mostrar_nomes.get():
            for i, (x, y) in enumerate(pontos):
                ax.annotate(
                    f"{nome}[{i}] ({x:g}, {y:g})",
                    (x, y), xytext=(4, 4),
                    textcoords="offset points",
                    fontsize=6, color=cor
                )

        return len(pontos)

    def configurar_eixos(self, ax, xs, ys, titulo):
        if xs and ys:
            margem_x = max((max(xs) - min(xs)) * 0.08, 5)
            margem_y = max((max(ys) - min(ys)) * 0.08, 5)
            ax.set_xlim(min(xs) - margem_x, max(xs) + margem_x)

            if self.inverter_y.get():
                ax.set_ylim(min(ys) - margem_y, max(ys) + margem_y)
            else:
                ax.set_ylim(max(ys) + margem_y, min(ys) - margem_y)
        else:
            ax.set_xlim(0, 480)
            ax.set_ylim(720, 0)

        ax.set_aspect("equal", adjustable="box")
        ax.set_xlabel("X (pixels)")
        ax.set_ylabel("Y (pixels)")
        ax.set_title(titulo)
        ax.grid(True, linestyle="--", linewidth=0.5, alpha=0.4)

    def plotar_csv(self):
        indice = self.seletor_registro.current()
        if indice < 0 or indice >= len(self.registros_csv):
            messagebox.showwarning(
                "Registro não selecionado",
                "Selecione um registro do CSV."
            )
            return

        registro = self.registros_csv[indice]
        pontos = registro["pontos"]

        fig, ax = plt.subplots(figsize=(10, 10))
        fig.canvas.manager.set_window_title(
            f"Plano 2D - CSV - Registro {indice + 1}"
        )

        xs = [p[0] for p in pontos]
        ys = [p[1] for p in pontos]

        total = self.desenhar_lista_pontos(
            ax, "oval", pontos, "#30343B", "Contorno oval"
        )

        # Fecha visualmente o contorno ligando o último ponto ao primeiro.
        if len(pontos) > 2:
            ax.plot(
                [pontos[-1][0], pontos[0][0]],
                [pontos[-1][1], pontos[0][1]],
                color="#30343B", linewidth=1.7, zorder=2
            )

        self.configurar_eixos(
            ax, xs, ys,
            f"Contorno facial - Registro {indice + 1}"
        )

        if self.mostrar_nomes.get():
            ax.legend(loc="best", fontsize=8)

        fig.text(
            0.02, 0.015,
            f"Registro CSV: {indice + 1} | "
            f"Linha original: {registro['linha_csv']} | "
            f"Total de pontos: {total}",
            fontsize=9
        )

        fig.tight_layout(rect=[0, 0.04, 1, 1])
        self.figura_atual = fig
        plt.show(block=False)

    def plotar_json(self):
        contornos = self.dados.get("contours", {})
        landmarks = self.dados.get("landmarks", {})

        fig, ax = plt.subplots(figsize=(12, 10))
        fig.canvas.manager.set_window_title(
            "Plano 2D - Landmarks Faciais"
        )

        total_pontos = 0
        todos_x = []
        todos_y = []

        for nome, lista in contornos.items():
            if not isinstance(lista, list):
                continue

            pontos = [p for p in lista if self.ponto_valido(p)]
            cor = CORES.get(nome, "#607D8B")
            rotulo = NOMES.get(nome, nome)

            total_pontos += self.desenhar_lista_pontos(
                ax, nome, pontos, cor, rotulo
            )
            todos_x.extend(p[0] for p in pontos)
            todos_y.extend(p[1] for p in pontos)

        if self.mostrar_landmarks.get():
            for nome, ponto in landmarks.items():
                if not self.ponto_valido(ponto):
                    continue

                x, y = ponto[0], ponto[1]
                todos_x.append(x)
                todos_y.append(y)

                ax.scatter(
                    [x], [y], color="red", edgecolors="white",
                    linewidths=0.8, s=55, zorder=5
                )

                if self.mostrar_nomes.get():
                    rotulo = NOMES_LANDMARKS.get(nome, nome)
                    ax.annotate(
                        f"{rotulo} ({x:g}, {y:g})",
                        (x, y), xytext=(5, -10),
                        textcoords="offset points",
                        fontsize=8, color="darkred",
                        fontweight="bold"
                    )

                total_pontos += 1

        captura = self.dados.get("capture", {})
        if isinstance(captura, dict):
            largura = captura.get("image_width", 480)
            altura = captura.get("image_height", 720)
        else:
            largura, altura = 480, 720

        self.configurar_eixos(
            ax, todos_x, todos_y, "Desenho facial no plano 2D"
        )

        if not todos_x:
            ax.set_xlim(0, largura)
            ax.set_ylim(altura, 0)

        if self.inverter_y.get() and not todos_x:
            ax.set_ylim(0, altura)

        if contornos:
            ax.legend(
                loc="upper left", bbox_to_anchor=(1.02, 1), fontsize=8
            )

        fig.text(
            0.02, 0.015,
            f"Total de pontos desenhados: {total_pontos}",
            fontsize=9
        )
        fig.tight_layout(rect=[0, 0.04, 0.80, 1])
        self.figura_atual = fig
        plt.show(block=False)

    def plotar(self):
        if self.modo_arquivo == "csv":
            if not self.registros_csv:
                messagebox.showwarning(
                    "Sem dados", "Primeiro carregue um CSV."
                )
                return
            self.plotar_csv()
            return

        if self.dados is None:
            messagebox.showwarning(
                "Sem dados", "Primeiro carregue um CSV ou JSON."
            )
            return

        self.plotar_json()

    # ------------------------------------------------------
    # EXPORTAÇÃO
    # ------------------------------------------------------

    def salvar_png(self):
        figura = self.figura_atual
        if figura is None:
            messagebox.showwarning(
                "Nenhum gráfico",
                "Clique primeiro em 'Plotar plano 2D'."
            )
            return

        caminho = filedialog.asksaveasfilename(
            title="Salvar desenho facial",
            defaultextension=".png",
            filetypes=[
                ("Imagem PNG", "*.png"),
                ("Imagem PDF", "*.pdf"),
                ("Imagem SVG", "*.svg")
            ]
        )
        if not caminho:
            return

        try:
            figura.savefig(
                caminho, dpi=300, bbox_inches="tight"
            )
            messagebox.showinfo(
                "Imagem salva", f"Arquivo salvo em:\n{caminho}"
            )
        except Exception as erro:
            messagebox.showerror("Erro ao salvar", str(erro))

    # ------------------------------------------------------
    # LIMPAR
    # ------------------------------------------------------

    def limpar(self):
        self.texto_json.delete("1.0", "end")
        self.dados = None
        self.registros_csv = []
        self.caminho_csv = None
        self.modo_arquivo = None

        self.seletor_registro.configure(
            values=("Nenhum CSV carregado",)
        )
        self.seletor_registro.set("Nenhum CSV carregado")
        self.info_csv.config(
            text="Abra um CSV com colunas oval_x0..35 e oval_y0..35."
        )
        self.status.config(text="Aguardando arquivo...")


if __name__ == "__main__":
    janela = tk.Tk()
    aplicacao = DesenhadorRosto(janela)
    janela.mainloop()
