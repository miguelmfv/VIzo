import 'package:flutter/material.dart';

//void main() => runApp(const MeuApp());

void main() {

  int idade = 21;
  final String nome = 'Miguel';
  double peso;
  peso = 6.4;
  const String cidade = 'Vila Flores';
  //nome = 'São Paulo'; num pode
  //cidade = 'São Paulo'; num pode
  print('Olá mundo! Eu sou $nome, tenho $idade anos e peso $peso kg. Nasci em $cidade');
  runApp(const MeuApp());
}

class MeuApp extends StatelessWidget {
  const MeuApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Teste Botão',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);
  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _mensagem = 'Aguardando ação';

  void _mostrarMensagem() {
    setState(
      () => _mensagem = 'Botão pressionado em ${DateTime.now().toLocal()}',
    );
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Mensagem: botão pressionado!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Teste Botão')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_mensagem),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _mostrarMensagem,
              child: const Text('Pressione-me'),
            ),
          ],
        ),
      ),
    );
  }
}
