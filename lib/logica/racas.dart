/// Listas de raças e grupos de risco.
/// Para mudar um grupo, é só acrescentar ou tirar o nome da lista.

const racasCachorro = [
  'SRD (vira-lata)',
  'Beagle',
  'Border Collie',
  'Boston Terrier',
  'Boxer',
  'Bulldog Francês',
  'Bulldog Inglês',
  'Chihuahua',
  'Cocker Spaniel',
  'Dachshund (Salsicha)',
  'Golden Retriever',
  'Husky Siberiano',
  'Labrador',
  'Lhasa Apso',
  'Maltês',
  'Pastor Alemão',
  'Pequinês',
  'Pinscher',
  'Pitbull',
  'Poodle',
  'Pug',
  'Rottweiler',
  'Schnauzer',
  'Shih-Tzu',
  'Spitz Alemão (Lulu)',
  'Yorkshire',
  'Outra',
];

const racasGato = [
  'SRD (vira-lata)',
  'Angorá',
  'Bengal',
  'Exótico',
  'Himalaio',
  'Maine Coon',
  'Persa',
  'Ragdoll',
  'Siamês',
  'Sphynx',
  'Outra',
];

/// Raças pequenas: maior risco de reação após vacina.
/// Também vale para qualquer cachorro com menos de 10 kg.
const racasPequenas = {
  'Yorkshire',
  'Shih-Tzu',
  'Poodle',
  'Maltês',
  'Pinscher',
  'Chihuahua',
  'Spitz Alemão (Lulu)',
  'Lhasa Apso',
};

/// Braquicefálicos (focinho curto): não sugerir passeio no calor.
const racasBraquicefalicas = {
  'Pug',
  'Bulldog Francês',
  'Bulldog Inglês',
  'Boxer',
  'Boston Terrier',
  'Shih-Tzu',
  'Lhasa Apso',
  'Pequinês',
  'Persa',
  'Himalaio',
  'Exótico',
};

bool ehRacaPequena(String raca, double pesoKg, bool ehCachorro) =>
    ehCachorro && (racasPequenas.contains(raca) || (pesoKg > 0 && pesoKg < 10));

bool ehBraquicefalico(String raca) => racasBraquicefalicas.contains(raca);

/// Avisos que aparecem na carteirinha e na tela Hoje.
List<String> avisosDaRaca(String raca, double pesoKg, bool ehCachorro) {
  final avisos = <String>[];
  if (ehRacaPequena(raca, pesoKg, ehCachorro)) {
    avisos.add(
        'Fique 30 min no vet após a vacina: raça pequena tem maior risco de reação.');
  }
  if (ehBraquicefalico(raca)) {
    avisos.add(
        'Focinho curto: evite passeio no calor. Prefira cedo de manhã ou à noite.');
  }
  return avisos;
}
