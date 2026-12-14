import 'package:iter/Utils/text.dart';

/// Os bairros que o seletor oferece e que o leitor de pacotes reconhece — uma
/// lista só, para os dois nunca discordarem.
///
/// O que a rota grava é o **texto**, e os gráficos agrupam por ele. Por isso
/// um nome que existe em mais de uma cidade leva a cidade depois do hífen
/// ("Centro - Caucaia"), e o de Fortaleza fica sem sufixo: com o mesmo texto,
/// o Centro de cada cidade virava uma barra só. Quem chega depois leva o
/// sufixo, e nada que já estava é renomeado — a rota gravada mudaria de
/// barra: o "Boa Esperança" de Maracanaú continua sem, e o de Itaitinga é
/// "Boa Esperança - Itaitinga". No leitor, quem diz de qual "Centro" a
/// etiqueta fala é a cidade do CEP lido (`cityOfCep`); sem CEP, ele ainda
/// tira o de Fortaleza.
///
/// Ordenada por [normalizeKey], e não pelo `compareTo` puro, que põe toda
/// letra acentuada depois do "z" — "Cágado" iria para depois de "Curió".
final List<String> bairrosDaRegiao = {
  ...fortaleza_bairros,
  ...caucaia_bairros,
  ...maracanau_bairros,
  ...itaitinga_bairros,
}.toList()..sort((a, b) => normalizeKey(a).compareTo(normalizeKey(b)));

/// As cidades da lista, com o nome e os bairros de cada uma.
///
/// Existe porque a cidade passou a vir da faixa do CEP (`cityOfCep`, em
/// `cepTable.dart`): com ela, um "Centro" casa com o Centro **daquela**
/// cidade, e não sempre com o de Fortaleza.
enum RegionCity {
  fortaleza('Fortaleza'),
  caucaia('Caucaia'),
  maracanau('Maracanaú'),

  /// A última a chegar, e por isso depois das outras: a ordem desta enum
  /// decide qual nome de outra cidade `matchBairroOrOtherCity` guarda, e a
  /// das três de antes não muda.
  itaitinga('Itaitinga');

  const RegionCity(this.label);

  /// O nome da cidade como ele aparece no sufixo dos bairros repetidos
  /// ("Centro - Caucaia").
  final String label;

  /// A lista desta cidade, com os nomes exatamente como a rota os grava.
  List<String> get bairros => switch (this) {
    RegionCity.fortaleza => fortaleza_bairros,
    RegionCity.caucaia => caucaia_bairros,
    RegionCity.maracanau => maracanau_bairros,
    RegionCity.itaitinga => itaitinga_bairros,
  };
}

final Map<RegionCity, Map<String, String>> _bairroKeys = {};

/// Chave normalizada → nome como está na lista de [city].
///
/// A chave é o [normalizeKey] do nome **sem** o sufixo `" - ${city.label}"`:
/// a etiqueta e os Correios imprimem "Centro", nunca "Centro - Caucaia", e é
/// a cidade do CEP que diz de qual Centro se trata. O valor continua sendo o
/// nome com o sufixo, porque é ele que a rota grava e os gráficos agrupam.
///
/// Fica em cache: o leitor consulta a cada etiqueta, e a lista não muda com o
/// app aberto.
Map<String, String> bairroKeysOf(RegionCity city) =>
    _bairroKeys.putIfAbsent(city, () {
      final suffix = ' - ${city.label}';
      return Map.unmodifiable({
        for (final bairro in city.bairros)
          normalizeKey(
            bairro.endsWith(suffix)
                ? bairro.substring(0, bairro.length - suffix.length)
                : bairro,
          ): bairro,
      });
    });

/// Nome como os Correios imprimem → nome da lista, por cidade.
///
/// Só para grafia que **não** casa exata depois de [normalizeKey], e só
/// dentro da cidade: um apelido diz como os Correios chamam um lugar de uma
/// cidade, e sem a cidade do CEP não há como saber de qual se fala.
///
/// Toda cidade tem a sua entrada, mesmo vazia, para quem consulta nunca
/// tropeçar numa cidade ausente.
const Map<RegionCity, Map<String, String>> correiosAliases = {
  RegionCity.fortaleza: {
    'Ellery': 'Vila Ellery',
    'Sapiranga-Coité': 'Sapiranga',
    'Boa Vista-Castelão': 'Boa Vista',
    'Manuel Sátiro': 'Manoel Sátiro',
    'Manoel Dias Branco': 'Manuel Dias Branco',
    'Guajiru': 'Guajeru',
    'Parque Genibaú': 'Genibaú',
    // O CEP Aberto chama assim os CEPs de Fortaleza que esta lista chama de
    // Santa Maria, e o ViaCEP também. Na lista, "Parque Santa Maria" é o de
    // Maracanaú, e nada é renomeado: com o CEP de lá, o nome continua exato
    // lá.
    'Parque Santa Maria': 'Santa Maria',
  },
  RegionCity.caucaia: {
    'Tabapuá Brasília II': 'Tabapuá Brasília',
    'Parque São Gerardo': 'São Gerardo - Caucaia',
  },
  RegionCity.maracanau: {},
  RegionCity.itaitinga: {
    'Jubuti': 'Jabuti',
    'Parque Dom Pedro II': 'Parque Dom Pedro',
  },
};

/// Nome da tabela de CEPs → nome da lista, por cidade, **antes** do exato.
///
/// Só o caminho da tabela (`bairroFromCorreios`, em `cepTable.dart`) usa;
/// o nome lido na etiqueta nunca passa por aqui. Existe para o nome que a
/// tabela dá e que **casa exato** com outro da lista: um apelido nunca seria
/// alcançado, porque o exato vence antes.
///
/// "São João do Tauape" é como o CEP Aberto chama CEPs que os Correios dão
/// como Tauape: medido contra a régua, 45 dos 65 CEPs de Fortaleza que
/// sairiam com o bairro errado sem aviso nenhum.
///
/// Toda cidade tem a sua entrada, mesmo vazia, como em [correiosAliases].
const Map<RegionCity, Map<String, String>> correiosOverrides = {
  RegionCity.fortaleza: {'São João do Tauape': 'Tauape'},
  RegionCity.caucaia: {},
  RegionCity.maracanau: {},
  RegionCity.itaitinga: {},
};

/// Nomes que a tabela de CEPs dá e que, de propósito, não são bairro da
/// lista — "Área Rural de Caucaia", por exemplo. Um CEP com esse nome fica
/// sem bairro pela tabela e cai no nome lido na etiqueta.
///
/// Não muda casamento nenhum: é o registro de que o nome foi visto e
/// decidido, para quem confere a tabela (a ferramenta que gera o asset e o
/// teste dele) separar "conhecido sem bairro" de "nome novo que ninguém
/// olhou". Escritos exatamente como o CEP Aberto os escreve: a ferramenta
/// compara o nome como ele veio.
///
/// Toda cidade tem a sua entrada, mesmo vazia, como em [correiosAliases].
const Map<RegionCity, Set<String>> correiosNamesWithoutBairro = {
  RegionCity.fortaleza: <String>{},
  RegionCity.caucaia: <String>{
    // O ViaCEP diz Urucutuba para esses CEPs, e o nome colidiria com o
    // Granja Lisboa de Fortaleza.
    'Granja Lisboa',
    'Área Rural de Caucaia',
  },
  RegionCity.maracanau: <String>{'Área Rural de Maracanaú'},
  RegionCity.itaitinga: <String>{'Área Rural de Itaitinga'},
};

List<String> fortaleza_bairros = [
  "Aerolândia",
  "Aeroporto",
  "Aldeota",
  "Alto da Balança",
  "Álvaro Weyne",
  "Alvorada",
  "Amadeu Furtado",
  "Ancuri",
  "Antonio Bezerra",
  "Aracapé",
  "Autran Nunes",
  "Barra do Ceará",
  "Barroso",
  "Bela Vista",
  "Benfica",
  "Boa Vista",
  "Bom Futuro",
  "Bom Jardim",
  "Bonsucesso",
  "Cais do Porto",
  "Cajazeiras",
  "Cambeba",
  "Canindezinho",
  "Carlito Pamplona",
  "Centro",
  "Cidade 2000",
  "Cidade dos Funcionários",
  "Coaçu",
  "Cocó",
  "Coqueirinho",
  "Conjunto Ceará I",
  "Conjunto Ceará II",
  "Conjunto Esperança",
  "Conjunto Palmeiras",
  "Couto Fernandes",
  "Cristo Redentor",
  "Curió",
  "Damas",
  "De Lourdes",
  "Demócrito Rocha",
  "Dendê",
  "Dias Macedo",
  "Dionísio Torres",
  "Dom Lustosa",
  "Dunas",
  "Edson Queiroz",
  "Engenheiro Luciano Cavalcante",
  "Farias Brito",
  "Fátima",
  "Floresta",
  "Genibaú",
  "Granja Lisboa",
  "Granja Portugal",
  "Guajeru",
  "Guararapes",
  "Henrique Jorge",
  "Itaoca",
  "Itaperi",
  "Jacarecanga",
  "Jangurussu",
  "Jardim América",
  "Jardim Cearense",
  "Jardim das Oliveiras",
  "Jardim Guanabara",
  "Jardim Iracema",
  "Jurema",
  "Joaquim Távora",
  "João XXIII",
  "Jóquei Clube",
  "José Bonifácio",
  "José de Alencar",
  "José Walter",
  "Lagoa Redonda",
  "Luciano Cavalcante",
  "Manuel Dias Branco",
  "Manoel Sátiro",
  "Maraponga",
  "Meireles",
  "Messejana",
  "Mondubim",
  "Monte Castelo",
  "Montese",
  "Moura Brasil",
  "Mucuripe",
  "Novo Mondubim",
  "Olavo Oliveira",
  "Padre Andrade",
  "Panamericano",
  "Papicu",
  "Parangaba",
  "Parque Araxá",
  "Parque Dois Irmãos",
  "Parque Iracema",
  "Parque Manibura",
  "Parque Presidente Vargas",
  "Parque Santa Rosa",
  "Parque São José",
  "Parquelândia",
  "Parreão",
  "Passaré",
  "Paupina",
  "Pedras",
  "Pici",
  "Pirambu",
  "Planalto Ayrton Senna",
  "Planalto Pici",
  "Potira",
  "Praia de Iracema",
  "Praia do Futuro I",
  "Praia do Futuro II",
  "Presidente Kennedy",
  "Prefeito José Walter",
  "Quintino Cunha",
  "Rachel de Queiroz",
  "Rodolfo Teófilo",
  "Sabiaguaba",
  "Salinas",
  "Santa Cecília",
  "Santa Maria",
  "Santa Rosa",
  "Santo Amaro",
  "Santos Dumont",
  "Sapiranga",
  "Serrinha",
  "São Bento",
  "São Gerardo",
  "São João do Tauape",
  "Siqueira",
  "Tauape",
  "Terras Belas",
  "Varjota",
  "Vicentina",
  "Vicente Pinzón",
  "Vila Ellery",
  "Vila Manoel Sátiro",
  "Vila Peri",
  "Vila União",
  "Vila Velha",
];

List<String> caucaia_bairros = [
  "Açude",
  "Alto do Garrote",
  "Araturi",
  "Arianópolis",
  "Barra Nova",
  "Bom Jesus",
  "Bom Princípio",
  "Cabatan",
  "Campo Grande",
  "Camurupim",
  "Capuan",
  "Caraúbas",
  "Carrapicho",
  "Catuana",
  "Centro - Caucaia",
  "Cigana",
  "Cipó",
  "Conjunto Metropolitano",
  "Cumbuco",
  "Curicaca",
  "Garrote",
  "Genipabu",
  "Grilo",
  "Guagiru",
  "Guararu",
  "Icaraí",
  "Iparana",
  "Itambé",
  "Itapoã",
  "Jandaiguaba",
  "Jardim Icaraí",
  "Junco",
  "Lago Verde",
  "Lagoa do Banana",
  "Lagoa dos Porcos",
  "Marechal Rondon",
  "Mestre Antônio",
  "Mirambé",
  "Nova Cigana",
  "Nova Metrópole",
  "Novo Pabussu",
  "Pabussu",
  "Pacheco",
  "Padre Júlio Maria",
  "Padre Romualdo",
  "Parque Albano",
  "Parque das Nações",
  "Parque Guadalajara",
  "Parque Leblon",
  "Parque Potira",
  "Parque Soledade",
  "Patrícia Gomes",
  "Paumirim",
  "Picuí",
  "Planalto Caucaia",
  "Salgado",
  "Santa Edwiges",
  "São Gerardo - Caucaia",
  "São Miguel",
  "Sítios Novos",
  "Tabapuá",
  "Tabapuá Brasília",
  "Tabuba",
  "Toco",
  "Tucunduba",
  "Urucutuba",
  "Vicente Arruda",
];

List<String> maracanau_bairros = [
  "Acaracuzinho",
  "Alto Alegre I",
  "Alto Alegre II",
  "Alto da Mangueira",
  "Antônio Justa",
  "Boa Esperança",
  "Boa Vista - Maracanaú",
  "Cágado",
  "Centro - Maracanaú",
  "Cidade Nova",
  "Coqueiral",
  "Distrito Industrial I",
  "Distrito Industrial III",
  "Furna da Onça",
  "Horto",
  "Industrial",
  "Jaçanaú",
  "Jardim Bandeirantes",
  "Jarí",
  "Jenipapeiro",
  "Jereissati I",
  "Jereissati II",
  "Luzardo Viana",
  "Menino Jesus de Praga",
  "Mucunã",
  "Novo Maracanaú",
  "Novo Oriente",
  "Olho D'Água",
  "Pajuçara",
  "Pajuçara Park",
  "Parque Santa Maria",
  "Parque Tijuca",
  "Parque Tropical",
  "Pau-Serrado",
  "Piratininga",
  "Santo Antônio",
  "Santo Sátiro",
  "Senador José Afonso Sancho",
  "Siqueira - Maracanaú",
  "Timbó",
];

// Dos nomes do CEP Aberto e da lista de cepsbrasil.com.br (2026-11-19).
List<String> itaitinga_bairros = [
  "Ancuri - Itaitinga",
  "Angorá",
  "Antônio Miguel",
  "Barrocão",
  "Boa Esperança - Itaitinga",
  "Caracanga",
  "Carapió",
  "Centro - Itaitinga",
  "Gereraú",
  "Jabuti",
  "Jibóia",
  "Lagoa de Dentro",
  "Parque Dom Pedro",
  "Parque Genezaré",
  "Parque Santo Antônio",
  "Pedras - Itaitinga",
  "Ponta da Serra",
  "Riachão",
  "Vila Machado",
];
