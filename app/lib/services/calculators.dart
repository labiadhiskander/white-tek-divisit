import 'dart:math' as math;

/// Calculateurs techniques simples : chaque résultat expose la formule et les
/// hypothèses retenues, affichées à l'utilisateur et reprises dans les rapports.
class CalcInput {
  final String key;
  final String label;
  final String unit;
  final double? defaultValue;
  const CalcInput(this.key, this.label, this.unit, [this.defaultValue]);
}

class CalcResult {
  final double value;
  final String unit;
  final String formula;
  final List<String> hypotheses;
  const CalcResult(this.value, this.unit, this.formula, this.hypotheses);
}

class Calculator {
  final String id;
  final String name;
  final List<CalcInput> inputs;
  final CalcResult Function(Map<String, double> v) compute;
  const Calculator(this.id, this.name, this.inputs, this.compute);
}

final calculators = <Calculator>[
  Calculator('surface', 'Surface et volume d\'un local', const [
    CalcInput('l', 'Longueur', 'm'),
    CalcInput('w', 'Largeur', 'm'),
    CalcInput('h', 'Hauteur', 'm'),
  ], (v) {
    final s = v['l']! * v['w']!;
    return CalcResult(s * v['h']!, 'm³', 'S = L × l = ${_f(s)} m² ; V = S × H',
        ['Local assimilé à un parallélépipède rectangle', 'Hauteur libre sous plafond']);
  }),
  Calculator('p_mono', 'Puissance active monophasée', const [
    CalcInput('u', 'Tension', 'V', 230),
    CalcInput('i', 'Intensité', 'A'),
    CalcInput('cos', 'Facteur de puissance cos φ', '', 0.9),
  ], (v) => CalcResult(v['u']! * v['i']! * v['cos']! / 1000, 'kW', 'P = U × I × cos φ',
      ['Régime sinusoïdal', 'Tension simple phase-neutre'])),
  Calculator('p_tri', 'Puissance active triphasée', const [
    CalcInput('u', 'Tension composée', 'V', 400),
    CalcInput('i', 'Intensité par phase', 'A'),
    CalcInput('cos', 'Facteur de puissance cos φ', '', 0.9),
  ], (v) => CalcResult(math.sqrt(3) * v['u']! * v['i']! * v['cos']! / 1000, 'kW', 'P = √3 × U × I × cos φ',
      ['Charge équilibrée sur les trois phases', 'Régime sinusoïdal'])),
  Calculator('s_tri', 'Puissance apparente triphasée', const [
    CalcInput('u', 'Tension composée', 'V', 400),
    CalcInput('i', 'Intensité par phase', 'A'),
  ], (v) => CalcResult(math.sqrt(3) * v['u']! * v['i']! / 1000, 'kVA', 'S = √3 × U × I',
      ['Charge équilibrée'])),
  Calculator('autonomie', 'Autonomie batterie (estimation)', const [
    CalcInput('ah', 'Capacité', 'Ah'),
    CalcInput('v', 'Tension nominale du parc', 'V', 48),
    CalcInput('p', 'Puissance de la charge', 'W'),
    CalcInput('eta', 'Rendement global', '', 0.9),
    CalcInput('dod', 'Profondeur de décharge admise', '', 0.8),
  ], (v) => CalcResult(v['ah']! * v['v']! * v['eta']! * v['dod']! / v['p']! * 60, 'min',
      't = C × U × η × DoD / P',
      ['Estimation linéaire, sans loi de Peukert', 'Batteries neuves à 20-25 °C', 'À confirmer par les données constructeur ou un essai de décharge'])),
  Calculator('froid', 'Puissance frigorifique (air)', const [
    CalcInput('q', 'Débit d\'air', 'm³/h'),
    CalcInput('dt', 'Écart de température soufflage/reprise', 'K'),
  ], (v) => CalcResult(1.2 * 1005 * (v['q']! / 3600) * v['dt']! / 1000, 'kW', 'P = ρ × cp × Qv × ΔT',
      ['ρ = 1,2 kg/m³ ; cp = 1005 J/(kg·K)', 'Chaleur sensible uniquement'])),
  Calculator('uniformite', 'Uniformité d\'éclairement', const [
    CalcInput('emin', 'Éclairement minimal mesuré', 'lux'),
    CalcInput('emoy', 'Éclairement moyen mesuré', 'lux'),
  ], (v) => CalcResult(v['emin']! / v['emoy']!, '', 'U0 = Emin / Emoy',
      ['Maillage de mesure à décrire dans les conditions de mesure'])),
  Calculator('occupation', 'Taux d\'occupation', const [
    CalcInput('used', 'Quantité occupée', 'u'),
    CalcInput('total', 'Capacité totale', 'u'),
  ], (v) => CalcResult(v['used']! / v['total']! * 100, '%', 'τ = occupé / total × 100', const [])),
  Calculator('densite', 'Densité de puissance', const [
    CalcInput('p', 'Puissance IT', 'kW'),
    CalcInput('s', 'Surface utile', 'm²'),
  ], (v) => CalcResult(v['p']! * 1000 / v['s']!, 'W/m²', 'd = P / S', const ['Surface utile hors circulations techniques'])),
];

String _f(double v) => v.toStringAsFixed(2);
