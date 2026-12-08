/// Cálculo de dose de vermífugo e faixa de antipulgas pelo peso.
/// A dose SEMPRE depende do produto: o tutor informa o que está na caixa
/// ("1 comprimido para cada X kg"). O app só faz a conta e arredonda
/// para cima em meio comprimido. Ex: 12 kg, 1 comp/10 kg → 1,5 comprimido.

class ResultadoDose {
  final String texto;
  final String? alerta;
  ResultadoDose(this.texto, {this.alerta});
}

ResultadoDose doseVermifugo({
  required double pesoKg,
  double kgPorComprimido = 10,
}) {
  if (pesoKg <= 0) {
    return ResultadoDose('Informe o peso do pet para calcular.');
  }
  if (pesoKg < 1) {
    return ResultadoDose('Pet com menos de 1 kg: peça a dose ao veterinário.',
        alerta: 'Muito pequeno para cálculo automático.');
  }
  final bruto = pesoKg / kgPorComprimido;
  final metade = (bruto * 2).ceil() / 2; // arredonda para cima em 0,5
  final txt = metade == metade.roundToDouble()
      ? metade.toStringAsFixed(0)
      : metade.toStringAsFixed(1).replaceAll('.', ',');
  final plural = metade > 1 ? 'comprimidos' : 'comprimido';
  return ResultadoDose(
    '$txt $plural (peso ${_kg(pesoKg)}, produto de 1 comp. a cada ${_kg(kgPorComprimido)})',
    alerta: 'Confira na bula da caixa antes de dar.',
  );
}

/// Antipulgas para CACHORRO: sugere a faixa de peso da embalagem.
ResultadoDose faixaAntipulgas({required double pesoKg, required bool ehCachorro}) {
  if (!ehCachorro) {
    return ResultadoDose(
      'Use antipulgas próprio para GATOS na faixa de ${_kg(pesoKg)}.',
      alerta: 'Nunca use antipulgas de cachorro em gato: pode intoxicar.',
    );
  }
  if (pesoKg < 2) {
    return ResultadoDose('Menos de 2 kg: peça orientação ao veterinário.',
        alerta: 'Abaixo da menor faixa comum.');
  }
  final String faixa;
  if (pesoKg <= 10) {
    faixa = '2 a 10 kg';
  } else if (pesoKg <= 20) {
    faixa = '10 a 20 kg';
  } else if (pesoKg <= 40) {
    faixa = '20 a 40 kg';
  } else {
    faixa = 'acima de 40 kg';
  }
  return ResultadoDose('Compre a embalagem da faixa $faixa.',
      alerta: 'As faixas mudam de marca para marca. Confira na caixa.');
}

String _kg(double v) =>
    '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1).replaceAll('.', ',')} kg';
